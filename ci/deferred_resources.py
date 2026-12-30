"""Source guard for resource constructors and native threaded loads.

Scan every runtime GDScript (not only scripts already in the map dependency
manifest). Only the direct literal later(func...:) argument's body is a
scheduling boundary: header/defaults, outer expressions, sibling arguments,
and arbitrary nested callbacks are not. Other sites must match reviewed,
function-local counts, including the main-only context.
This is deliberately not a full GDScript dataflow/type analysis: dynamic
aliases, imported scene dependencies and arbitrary Callable arguments still
require review. Native ResourceLoader.load_threaded_request has no safe
later() boundary; even on main it can enqueue real work in the worker pool.
Runtime BuilderDeferredTrial and the main-thread guards are
the independent execution checks.
"""
from __future__ import annotations
import argparse
import collections
import hashlib
import importlib.util
import json
import re
from pathlib import Path

_spec = importlib.util.spec_from_file_location("bake_dependencies", Path(__file__).with_name("bake_dependencies.py"))
_deps = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_deps)
DANGEROUS = {"Label3D", "NoiseTexture2D", "GradientTexture1D",
             "GradientTexture2D", "CurveTexture", "CurveXYZTexture"}
NATIVE_THREADED_LOAD = "ResourceLoader.load_threaded_request"
MANIFEST = "maps/builder_deferred_exceptions.json"
EXCLUDED = {"tools", "tests"}  # independently executed validation/authoring tools


def lex(text):
    return [m for m in _deps.TOKEN.finditer(text) if not m.group().startswith("#")]


def bracket_ends(ts):
    ends, stack = {}, []
    pairs = {"(": ")", "[": "]", "{": "}"}
    for i, t in enumerate(ts):
        if t in pairs:
            stack.append((i, pairs[t]))
        elif t in pairs.values():
            if not stack or stack[-1][1] != t:
                raise ValueError(f"unbalanced closing token {t}")
            start, _ = stack.pop()
            ends[start] = i
    if stack:
        raise ValueError("unbalanced opening token")
    return ends


def function_names(text, matches):
    # Named functions can be nested inside a class, but anonymous callbacks
    # belong to the enclosing named function. Use indentation and source
    # token offsets rather than grep: multiline strings/comments are one token.
    lines = text.splitlines(keepends=True)
    offsets, pos = [], 0
    for line in lines:
        offsets.append(pos)
        pos += len(line)
    import bisect
    scopes, active = [], []
    first_on_line = {}
    for i, m in enumerate(matches):
        line = bisect.bisect_right(offsets, m.start()) - 1
        first_on_line.setdefault(line, i)
    names = [m.group() for m in matches]
    for line, first in first_on_line.items():
        raw = lines[line]
        indent = len(raw.expandtabs(8)) - len(raw.lstrip(" \t").expandtabs(8))
        # A continuation in a bracket can start at column zero; no declaration
        # there means it cannot start another named scope.
        while active and indent <= active[-1][0]:
            active.pop()
        i = first
        while i < len(names) and names[i] in {"static", "async"}:
            i += 1
        if i+1 < len(names) and names[i] in {"class", "func"} and re.fullmatch(r"[A-Za-z_]\w*", names[i+1]):
            active.append((indent, names[i], names[i+1]))
        scopes.append((first, ".".join(x[2] for x in active) or "(top)"))
    answer = []
    j = 0
    for i in range(len(matches)):
        while j+1 < len(scopes) and scopes[j+1][0] <= i:
            j += 1
        answer.append(scopes[j][1])
    return answer


def literal_lambda_bodies(text, matches, ends):
    # Each anonymous/named function expression owns only its actual statement
    # body. Top-level commas or closing delimiters belong to the surrounding
    # call; multiline dedent and inline end-of-line also end the body.
    # Bracketed subexpressions may span lines without ending the body.
    import bisect
    ts = [m.group() for m in matches]
    offsets, pos = [], 0
    lines = text.splitlines(keepends=True)
    for line in lines:
        offsets.append(pos)
        pos += len(line)
    token_lines = [bisect.bisect_right(offsets, m.start()) - 1 for m in matches]
    indents = [len(x.expandtabs(8)) - len(x.lstrip(" \t").expandtabs(8)) for x in lines]
    bodies = {}
    for i, token in enumerate(ts):
        if token != "func":
            continue
        opening = i + 1
        # Named function expressions are not direct later arguments, but they
        # still make a nested scope that an outer safe lambda must not bless.
        if opening < len(ts) and re.fullmatch(r"[A-Za-z_]\w*", ts[opening]):
            opening += 1
        if opening >= len(ts) or ts[opening] != "(":
            continue
        colon = ends[opening] + 1
        if ts[colon:colon+2] == ["-", ">"]:
            colon += 2
            while colon < len(ts) and ts[colon] not in {":", ",", ")", "]", "}"}:
                colon = ends[colon] + 1 if colon in ends else colon + 1
        if colon >= len(ts) or ts[colon] != ":" or colon+1 == len(ts):
            continue
        body = colon+1
        multiline = token_lines[body] > token_lines[colon]
        # A multiline lambda must start on a genuinely indented line.
        if multiline and indents[token_lines[body]] <= indents[token_lines[i]]:
            continue
        end = body
        while end < len(ts):
            if ts[end] in {",", ")", "]", "}"}:
                break
            if multiline:
                if (end > body and token_lines[end] > token_lines[end-1]
                        and indents[token_lines[end]] <= indents[token_lines[i]]):
                    break
            elif token_lines[end] > token_lines[colon]:
                # Inline statements may contain a multiline bracketed
                # expression; its next top-level token is outside the lambda
                # unless it returns on the same line as its closing bracket.
                if end == body or token_lines[end] > token_lines[end-1]:
                    break
            end = ends[end]+1 if end in ends else end+1
        if body < end:
            bodies[i] = (body, end)
    return bodies


def direct_lambda_argument(ts, opening, closing, ends, bodies):
    # Admit a raw anonymous function (optionally grouped in parentheses).
    # A method call, bind(), conditional or other expression around that
    # function is evaluated before later and is not a scheduling boundary.
    i, wrappers = opening+1, []
    while i < closing and ts[i] == "(":
        wrappers.append(ends[i])
        i += 1
    if ts[i:i+2] != ["func", "("] or i not in bodies:
        return None
    _, end = bodies[i]
    for wrapper in reversed(wrappers):
        if end != wrapper:
            return None
        end += 1
    if end != closing and not (end < closing and ts[end] == ","):
        return None
    return i


def native_threaded_load(ts, i, ends, can_group):
    # Match a literal singleton receiver with optional grouping and identifier
    # casts. A helper invocation taking ResourceLoader as an argument is not
    # itself the singleton, and its returned object is outside static proof.
    if ts[i] != "ResourceLoader" or (i and ts[i-1] == "."):
        return False
    first, after = i, i+1
    while True:
        if ts[after:after+1] == ["as"]:
            j = after+1
            if j >= len(ts) or not re.fullmatch(r"[A-Za-z_]\w*", ts[j]):
                break
            j += 1
            while (ts[j:j+1] == ["."] and j+1 < len(ts)
                   and re.fullmatch(r"[A-Za-z_]\w*", ts[j+1])):
                j += 2
            # A cast used as a receiver needs parentheses. A cast may also
            # be supplied directly as the first argument of Callable().
            if ts[j:j+1] not in ([")"], [","]):
                break
            after = j
            continue
        opening = first-1
        if (opening >= 0 and ts[opening] == "(" and ends.get(opening) == after
                and can_group(opening)):
            first, after = opening, after+1
            continue
        break

    # Count both direct calls and members taken as a Callable. Literal
    # Callable()/call()/indexed forms can schedule the same engine API.
    if ts[after:after+2] == [".", "load_threaded_request"]:
        return True

    def method_at(j):
        # StringName literals are tokenized as & followed by the string.
        if j < len(ts) and ts[j] == "&":
            j += 1
        return j < len(ts) and _deps.string(ts[j]) == "load_threaded_request"

    if ts[after:after+1] == ["["]:
        return method_at(after+1)
    if (ts[after:after+1] == ["."] and len(ts) > after+2 and ts[after+2] == "("
            and ts[after+1] in {"call", "callv", "call_deferred", "call_deferred_thread_group", "call_thread_safe"}):
        return method_at(after+3)
    return (first >= 2 and ts[first-2:first] == ["Callable", "("]
            and ts[after:after+1] == [","] and method_at(after+1))


def scan_source(text):
    matches = lex(text)
    ts = [m.group() for m in matches]
    ends = bracket_ends(ts)
    scopes = function_names(text, matches)
    lambda_bodies = literal_lambda_bodies(text, matches, ends)
    # Normalize standalone continuation tokens for this selector without
    # changing the reviewed constructor/function fingerprints.
    native_positions = [i for i, t in enumerate(ts) if t != "\\"]
    native_tokens = [ts[i] for i in native_positions]
    native_ends = ends if len(native_tokens) == len(ts) else bracket_ends(native_tokens)

    def can_group(opening):
        if not opening:
            return True
        previous = native_tokens[opening-1]
        if previous in {"return", "await", "not", "and", "or", "in", "is", "if", "else", "as"}:
            return True
        # Do not mistake a named invocation or a callable result for
        # parentheses grouping a single receiver, e.g. other(ResourceLoader).
        value_before = (re.fullmatch(r"[A-Za-z_]\w*", previous)
                        or previous in {")", "]", "}"}
                        or previous[:1] in {'"', "'"}
                        or previous.isdigit())
        if not value_before:
            return True
        before_index = native_positions[opening-1]
        open_index = native_positions[opening]
        gap = text[matches[before_index].end():matches[open_index].start()]
        # Grouping at the start of a separate physical statement remains
        # valid; explicit continuation tokens prevent treating a split call
        # as a new statement.
        return "\n" in gap and "\\" not in ts[before_index+1:open_index]

    native_sites = {pos for i, pos in enumerate(native_positions)
                    if native_threaded_load(native_tokens, i, native_ends, can_group)}
    direct_later, keep_ranges, later_calls = set(), [], []
    for i, t in enumerate(ts):
        if t not in {"later", "keep"} or (i and ts[i-1] == "func"):
            continue
        opening = i+1
        if ts[opening:opening+3] == [".", "call", "("]:
            opening += 2
        if opening >= len(ts) or ts[opening] != "(":
            continue
        pair = (opening, ends[opening])
        if t == "keep":
            keep_ranges.append(pair)
        else:
            later_calls.append(i)
            # Only the literal first argument's body is deferred. In
            # particular a constructor in another argument or lambda header
            # is evaluated outside that proven scheduling boundary.
            direct = direct_lambda_argument(ts, *pair, ends, lambda_bodies)
            if direct is not None:
                direct_later.add(direct)
    issues = []
    line = lambda i: text.count("\n", 0, matches[i].start())+1
    for i in later_calls:
        if any(a < i < b for a, b in keep_ranges):
            issues.append(f"line {line(i)}: later inside keep callback")
    found, safe, samples = collections.Counter(), collections.Counter(), {}
    # Reviewed exceptions pin the tokenized *whole enclosing function*: moving
    # an existing constructor out of its main-thread guard without increasing
    # its count still requires a new human review. Comments/whitespace do not.
    bodies = collections.defaultdict(list)
    for scope, token in zip(scopes, ts):
        bodies[scope].append(token)
    fingerprint = lambda scope: hashlib.sha256(json.dumps(bodies[scope], ensure_ascii=False, separators=(",", ":")).encode("utf-8")).hexdigest()
    for i, t in enumerate(ts):
        kind = None
        if i in native_sites:
            kind = NATIVE_THREADED_LOAD
        elif t in DANGEROUS and ts[i+1:i+3] == [".", "new"]:
            kind = t
        elif (t == "ClassDB" and ts[i+1:i+4] == [".", "instantiate", "("]
              and i+4 < len(ts) and _deps.string(ts[i+4]) in DANGEROUS):
            kind = _deps.string(ts[i+4])
        if kind is None:
            continue
        key = f"{scopes[i]}|{kind}"
        # An arbitrary nested lambda can be handed to a worker even when
        # declared inside a main callback. Only its own direct later proof
        # counts, not the enclosing lambda; headers never count as bodies.
        enclosing = max((start for start, (_, end) in lambda_bodies.items()
                         if start < i < end), default=None)
        if (kind != NATIVE_THREADED_LOAD and enclosing in direct_later
                and lambda_bodies[enclosing][0] <= i):
            safe[key] += 1
            if any(a < i < b for a, b in keep_ranges):
                issues.append(f"line {line(i)}: deferred constructor inside keep callback")
        else:
            found[key] += 1
            samples.setdefault(key, {"line": line(i), "fingerprint": fingerprint(scopes[i])})
    return dict(found), dict(safe), samples, issues


def inventory(project):
    pending, deferred, issues = {}, {}, []
    for path in sorted(project.rglob("*.gd")):
        rel = path.relative_to(project)
        if rel.parts[0] in EXCLUDED or any(p.startswith(".") for p in rel.parts):
            continue
        # Whole project includes UI/Gallery so a new reachable class cannot
        # avoid detection simply because it was not in the old map closure.
        name = rel.as_posix()
        try:
            counts, later, lines, errors = scan_source(path.read_text(encoding="utf-8"))
        except ValueError as e:
            issues.append(f"{name}: {e}")
            continue
        if counts:
            pending[name] = {key: {"count": count, **lines[key]} for key, count in counts.items()}
        if later:
            deferred[name] = later
        issues.extend(f"{name}: {error}" for error in errors)
    # Imported/binary resources are outside lexical analysis; explicit text
    # resources with the risky types must not appear silently either.
    for suffix in ("*.tscn", "*.tres"):
        for path in sorted(project.rglob(suffix)):
            rel = path.relative_to(project)
            if rel.parts[0] in EXCLUDED or any(p.startswith(".") for p in rel.parts):
                continue
            for kind in DANGEROUS:
                if re.search(r'\btype\s*=\s*"' + kind + r'"', path.read_text(encoding="utf-8")):
                    issues.append(f"{rel.as_posix()}: deferred resource in scene/resource: {kind}; review main-only load")
    return pending, deferred, issues


def audit(project, manifest):
    pending, _, issues = inventory(project)
    if set(manifest) != {"version", "reviewed"} or manifest.get("version") != 1 or not isinstance(manifest.get("reviewed"), dict):
        return issues + ["bad deferred resource review manifest"]
    reviewed = manifest["reviewed"]
    for name, counts in pending.items():
        records = reviewed.get(name, {})
        if not isinstance(records, dict):
            issues.append(f"{name}: bad constructor review object")
            continue
        for key, rec in counts.items():
            accepted = records.get(key)
            if (not isinstance(accepted, dict) or set(accepted) != {"count", "reason", "fingerprint"}
                    or accepted["count"] != rec["count"]
                    or accepted["fingerprint"] != rec["fingerprint"] or not isinstance(accepted["reason"], str)
                    or not accepted["reason"].strip()):
                if key.endswith("|" + NATIVE_THREADED_LOAD):
                    issues.append(f"{name}:{rec['line']}: unreviewed native threaded load {key} x{rec['count']}; use the bounded reader")
                else:
                    issues.append(f"{name}:{rec['line']}: unreviewed deferred constructor {key} x{rec['count']}")
        for key in set(records)-set(counts):
            issues.append(f"{name}: stale constructor review {key}")
    for name in set(reviewed)-set(pending):
        issues.append(f"{name}: stale constructor review path")
    return sorted(issues)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=Path(__file__).resolve().parent.parent/"fishing_3d")
    parser.add_argument("--inventory", action="store_true")
    args = parser.parse_args()
    if args.inventory:
        pending, deferred, issues = inventory(args.project)
        print(json.dumps({"nonlocal": pending, "literal_later": deferred, "issues": issues},
                         ensure_ascii=False, indent=2))
        return int(bool(issues))
    errors = audit(args.project, json.loads((args.project/MANIFEST).read_text(encoding="utf-8")))
    if errors:
        print("\n".join(errors))
        return 1
    print("BUILDER DEFERRED SOURCE PASS")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
