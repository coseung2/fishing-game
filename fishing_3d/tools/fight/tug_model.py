"""Reference for scripts/fishing/TugFight.gd: a continuous tug-of-war fish fight.

Pure Python, no dependencies. The GDScript port follows this file line by line,
including the random number generator (a 32-bit xorshift, so both sides draw
the same numbers from the same seed) and the policies A, B, C1, C2 used by
tests/TugFightTrial.gd and tools/fight/fight_video.gd.

Units: kilograms force (kgf) for loads, metres, seconds.
Run: python3 tools/fight/tug_model.py   (prints the A/B/C table for a few seeds)
"""

import math
import sys

DT = 1.0 / 60.0
DRAG_STEPS = 20
DRAG_MIN = 0.1        # kgf at step 0
DRAG_PER_STEP = 0.3   # kgf per wheel notch
REEL_SPEED = 0.9      # m/s of line wound at the spool with no load
LIFT_REACH = 2.2      # m of line a fully raised rod takes back
SPOOL = 100.0         # m of line on the spool
SLACK_LIMIT = 4.0     # s of a loose line before the hook falls out
SLACK_TAUT = 0.02     # kgf: below this the line is loose
LAND_REACH = 2.8      # horizontal m from actual feet to net a beaten fish
LAND_STAMINA = 0.22
MODES = ("run", "turn", "rest", "dive")


def clamp(x, a, b):
    return a if x < a else (b if x > b else x)


def move_toward(x, to, d):
    return to if abs(to - x) <= d else x + math.copysign(d, to - x)


def smoothstep(a, b, x):
    t = clamp((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def wrap(a):
    return (a + math.pi) % (2.0 * math.pi) - math.pi


class Rng:
    """xorshift32, the same in GDScript (masked to 32 bits there too)."""

    def __init__(self, seed):
        self.s = ((seed & 0x7FFFFFFF) * 2654435761 + 1) & 0xFFFFFFFF or 1

    def next(self):
        s = self.s
        s ^= (s << 13) & 0xFFFFFFFF
        s ^= s >> 17
        s ^= (s << 5) & 0xFFFFFFFF
        self.s = s & 0xFFFFFFFF
        return self.s / 4294967296.0

    def range(self, a, b):
        return a + (b - a) * self.next()


class TugFight:
    def __init__(self, seed, weight_kg, speed, difficulty, pattern, line_strength,
                 cast_m, water_depth=3.0, drag_step=6):
        self.rng = Rng(seed)
        w = max(0.02, weight_kg)
        self.weight = w
        self.pattern = pattern
        self.line_limit = line_strength * 0.03
        self.hook_limit = min(5.0, 1.3 + 0.9 * w)
        self.force = 0.15 + 1.1 * w ** 0.85 * (0.8 + 0.4 * speed)
        self.top_speed = 0.9 + 0.9 * speed + 0.5 * w ** 0.3
        self.water = self.force / self.top_speed        # kgf per m/s through the water
        self.endurance = 1.5 * (0.7 + difficulty / 60.0) * w ** 0.39
        self.depth_max = clamp(water_depth, 0.6, 12.0)
        self.drag_step = drag_step
        self.heat = 0.0
        self.rod = 0.3
        self.stance = (0.0, 0.0)
        self.side = 0.0
        self.fx = 0.0
        self.fy = max(4.0, cast_m)
        self.fz = min(0.8, self.depth_max)
        self.heading = self.rng.range(-0.6, 0.6)
        self.aim = self.heading
        self.stamina = 1.0
        self.mode = "run"
        self.mode_left = self.rng.range(2.5, 4.5)
        self.line = self._path() - 0.15
        self.tension = 0.0
        self.line_wear = 0.0
        self.hook_wear = 0.0
        self.slack_time = 0.0
        self.slip = 0.0
        self.reel_rate = 0.0
        self.result = ""
        self.time = 0.0
        self.peak = 0.0

    # --- what the gauge shows -------------------------------------------
    def drag(self):
        return DRAG_MIN + DRAG_PER_STEP * self.drag_step

    def drag_now(self):
        """A hot drag grabs: it holds more than it is set to."""
        return self.drag() * (1.0 + 0.6 * smoothstep(0.55, 1.0, self.heat))

    def limit(self):
        return min(self.line_limit, self.hook_limit)

    def weakest(self):
        return "line" if self.line_limit <= self.hook_limit else "hook"

    def overload(self):
        return max(self.line_wear, self.hook_wear)

    # --- geometry --------------------------------------------------------
    def _tip_height(self):
        return 1.2 + 1.5 * self.rod

    def _distance(self):
        dx, dy, dz = self.fx - self.side, self.fy - self.stance[1], self.fz + self._tip_height()
        return math.sqrt(dx * dx + dy * dy + dz * dz)

    def _path(self):
        return self._distance() + LIFT_REACH * self.rod

    def _stiffness(self):
        line = self.line_limit / (0.25 * max(self.line, 1.0))
        rod = self.line_limit / (0.3 + 1.1 * self.rod)
        return 1.0 / (1.0 / line + 1.0 / rod)

    def reach(self):
        """Landing distance from the feet; rod steering is not body movement."""
        dx, dy = self.fx - self.stance[0], self.fy - self.stance[1]
        return math.sqrt(dx * dx + dy * dy)

    # --- the fish's mind -------------------------------------------------
    def _next_mode(self):
        a, b, c = self.rng.next(), self.rng.next(), self.rng.next()
        s = self.stamina
        weights = {"run": 0.05 + 0.5 * s, "turn": 0.3, "rest": 0.15 + 0.7 * (1.0 - s),
                   "dive": 0.2 * s}
        if self.pattern == "dash":
            weights["run"] *= 1.6
        elif self.pattern == "dive":
            weights["dive"] *= 2.5
        elif self.pattern in ("erratic", "pattern_shift"):
            weights["turn"] *= 1.7
        if self.reach() < 8.0 and s > 0.35:
            weights["run"] *= 2.5          # a fresh fish bolts when it sees the bank
        if self.mode in weights:
            weights[self.mode] *= 0.35     # a fish rarely repeats itself
        total = sum(weights[m] for m in MODES)
        pick = a * total
        mode = MODES[-1]
        for m in MODES:
            pick -= weights[m]
            if pick <= 0.0:
                mode = m
                break
        self.mode = mode
        quick = 0.6 if self.pattern in ("erratic", "pattern_shift") else 1.0
        if mode == "run":
            self.mode_left = (3.0 + 6.0 * b) * (0.5 + s) * quick
            self.aim = math.atan2(self.fx - self.stance[0], self.fy - self.stance[1]) + (c - 0.5) * 1.8
        elif mode == "turn":
            self.mode_left = (1.5 + 2.5 * b) * quick
            self.aim = self.heading + (1.0 if c > 0.5 else -1.0) * (1.2 + 1.2 * b)
        elif mode == "rest":
            self.mode_left = 1.5 + 3.5 * b
            self.aim = self.heading
        else:
            self.mode_left = (2.0 + 3.0 * b) * quick
            self.aim = math.atan2(self.fx - self.stance[0], self.fy - self.stance[1]) + (c - 0.5) * 1.2

    def _effort(self):
        share = {"run": 1.0, "turn": 0.7, "rest": 0.12, "dive": 0.85}[self.mode]
        return share * (0.25 + 0.75 * self.stamina)

    # --- one step --------------------------------------------------------
    def step(self, dt, reel, lift, drag_delta, sweep, free_spool=False, feet=(0.0, 0.0)):
        """reel: left button held. lift: right button held. drag_delta: wheel
        notches. sweep: rod steering relative to feet. feet: accepted walking
        displacement (right, forward) in fixed cast axes. free_spool: the
        bail is open, so the spool gives line at almost no load."""
        if self.result:
            return
        self.time += dt
        self.drag_step = int(clamp(self.drag_step + drag_delta, 0, DRAG_STEPS))
        self.side = feet[0] + move_toward(self.side - self.stance[0], clamp(sweep, -6.0, 6.0), 6.0 * dt)
        self.stance = feet
        goal = 1.0 if lift else (0.55 if reel else 0.12)
        self.rod = move_toward(self.rod, goal, (1.6 if goal > self.rod else 2.2) * dt)

        self.mode_left -= dt
        if self.mode_left <= 0.0:
            self._next_mode()

        # The pull of the line at the fish, from the fish toward the rod tip.
        dist = max(self._distance(), 0.05)
        ux = (self.side - self.fx) / dist
        uy = (self.stance[1] - self.fy) / dist
        uz = -(self.fz + self._tip_height()) / dist
        # Heading: the fish steers toward its aim; a tight line turns its head
        # toward the rod, more so when it pulls from the side.
        hx, hy = math.sin(self.heading), math.cos(self.heading)
        steer = wrap(self.aim - self.heading) * (0.8 + 1.2 * self.stamina)
        flat = max(math.sqrt(ux * ux + uy * uy), 0.001)
        side_pull = (hx * uy - hy * ux) / flat          # sin of the angle from heading to line
        turn = -0.9 * clamp(self.tension / self.force, 0.0, 2.0) * side_pull
        self.heading = wrap(self.heading + (steer + turn) * dt)
        if self.mode != "rest":
            self.aim = wrap(self.aim + turn * dt * 0.6)

        effort = self._effort()
        thrust = self.force * effort
        hx, hy = math.sin(self.heading), math.cos(self.heading)
        down = 0.6 if self.mode == "dive" else (0.0 if self.fz > 0.6 else -0.25)
        vx = (thrust * hx + self.tension * ux) / self.water
        vy = (thrust * hy + self.tension * uy) / self.water
        vz = (thrust * down + self.tension * uz) / self.water
        self.fx += vx * dt
        self.fy = max(0.5, self.fy + vy * dt)
        self.fz = clamp(self.fz + vz * dt, 0.0, self.depth_max)

        # The line: stretch over line and rod, the drag gives, the reel winds.
        k = self._stiffness()
        path = self._path()
        held = 0.02 if free_spool else self.drag_now()
        pull = k * max(0.0, path - self.line)
        self.slip = 0.0
        if pull > held:
            self.slip = (pull - held) / (k * 0.06)
            self.line += self.slip * dt
        pull = k * max(0.0, path - self.line)
        self.reel_rate = 0.0
        if reel and not free_spool:
            self.reel_rate = REEL_SPEED * clamp((held - pull) / (0.3 * held + 0.05), 0.0, 1.0)
            self.line = max(0.5, self.line - self.reel_rate * dt)
        self.tension = k * max(0.0, path - self.line)
        self.peak = max(self.peak, self.tension)
        self.heat = max(0.0, self.heat + (self.slip * held * 0.05 - self.heat * 0.18) * dt)

        # The fish tires against the line and gets its breath back when it rests.
        load = clamp(self.tension / self.force, 0.0, 1.6)
        drain = 0.003 + 0.010 * effort + 0.030 * load * (0.35 + 0.65 * effort)
        rest = 0.0
        if self.tension < 0.15 * self.force:
            rest = 0.025 * (1.0 - self.tension / (0.15 * self.force)) * (1.0 if self.mode == "rest" else 0.4)
        self.stamina = clamp(self.stamina + (rest - drain / self.endurance) * dt, 0.0, 1.0)

        # Each link wears while it is held near or over what it can take.
        self.line_wear = self._wear(self.line_wear, self.tension / self.line_limit, dt)
        self.hook_wear = self._wear(self.hook_wear, self.tension / self.hook_limit, dt)
        if self.tension < SLACK_TAUT:
            self.slack_time += dt * (1.0 + 0.5 * clamp(self.line - path, 0.0, 4.0))
        else:
            self.slack_time = max(0.0, self.slack_time - 2.0 * dt)

        if self.line_wear >= 1.0 or self.tension >= 1.3 * self.line_limit:
            self.result = "line_break" if self.line_limit <= self.hook_limit or self.line_wear >= self.hook_wear else "hook_pulled"
        elif self.hook_wear >= 1.0 or self.tension >= 1.3 * self.hook_limit:
            self.result = "hook_pulled"
        elif self.line >= SPOOL:
            self.result = "spool_out"
        elif self.slack_time >= SLACK_LIMIT:
            self.result = "slack_off"
        elif self.reach() <= LAND_REACH and self.stamina <= LAND_STAMINA:
            self.result = "landed"

    @staticmethod
    def _wear(wear, share, dt):
        if share > 0.9:
            return wear + (share - 0.9) / 0.1 * dt
        return max(0.0, wear - 0.25 * dt)


# --- policies: what a player does, read only from what the gauge shows ----

class Policy:
    """Returns (reel, lift, drag_delta, side) for one tick."""

    def __init__(self, kind):
        self.kind = kind
        self.pump_up = True
        self.wheel_wait = 0.0

    def __call__(self, f, dt):
        limit = f.limit()
        if self.kind == "A":
            delta = 0
            self.wheel_wait -= dt
            want = int(clamp(round((0.55 * limit - DRAG_MIN) / DRAG_PER_STEP), 0, DRAG_STEPS))
            if f.heat > 0.7:
                want -= 1
            if self.wheel_wait <= 0.0 and want != f.drag_step:
                delta = 1 if want > f.drag_step else -1
                self.wheel_wait = 0.15
            t = f.tension
            side = -clamp(f.fx / 3.0, -1.0, 1.0) * 4.2
            if t > 0.8 * limit:
                return False, False, delta, side
            if f.slip > 0.05:
                return False, True, delta, side
            if t < 0.12 * limit:
                return True, True, delta, side
            if t < 0.75 * f.drag() and self.pump_up:
                return True, False, delta, side
            if self.pump_up and f.rod >= 0.95:
                self.pump_up = False
            elif not self.pump_up and f.rod <= 0.6:
                self.pump_up = True
            return (not self.pump_up), self.pump_up, delta, side
        if self.kind == "B":
            return True, True, (1 if f.drag_step < DRAG_STEPS else 0), 0.0
        if self.kind == "C1":
            return False, False, (-1 if f.drag_step > 0 else 0), 0.0
        return False, False, 0, 0.0


FISH = {
    # name: (weight_kg, speed, difficulty, pattern) from catalog.json and SizeClass
    "small": (0.018 * 24 ** 3 / 1000.0, 0.65, 22, "steady"),   # 붕어 24 cm, ~250 g
    "big": (0.017 * 52 ** 3 / 1000.0, 0.7, 26, "steady"),      # 잉어 52 cm, ~2.4 kg
}


def run(kind, fish, seed, shift=0, log=None, limit_s=400.0):
    w, speed, diff, pattern = FISH[fish]
    f = TugFight(seed, w, speed, diff, pattern, 102, 22.0, 3.0)
    p = Policy(kind)
    queue = [(False, False, 0, 0.0)] * shift
    next_log = 0.0
    while not f.result and f.time < limit_s:
        act = p(f, DT)
        queue.append(act)
        reel, lift, delta, side = queue.pop(0)
        f.step(DT, reel, lift, delta, side)
        if log is not None and f.time >= next_log:
            next_log += 1.0
            log.append("t=%5.1f mode=%-4s T=%.2f lim=%.2f(%s) line=%5.1f drag=%.1f heat=%.2f st=%.2f reach=%5.1f in=%s%s%+d" % (
                f.time, f.mode, f.tension, f.limit(), f.weakest(), f.line, f.drag(), f.heat,
                f.stamina, f.reach(), "L" if reel else "-", "R" if lift else "-", delta))
    return f


if __name__ == "__main__":
    seeds = [int(a) for a in sys.argv[1:]] or list(range(1, 13))
    for fish in ("small", "big"):
        for kind in ("A", "B", "C1", "C2"):
            rows = []
            for s in seeds:
                f = run(kind, fish, s)
                rows.append("%s %.0fs %.2f/%.2f" % (f.result or "-", f.time, f.peak, f.limit()))
            print(fish, kind, " | ".join(rows))
