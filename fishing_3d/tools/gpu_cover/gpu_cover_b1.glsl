#[compute]
#version 450

// Isolated B1: visibility compaction only. Keep the authored cell and LOD,
// geometry, materials and poses. CPU supplies outward frustum planes in tile
// space and a local mesh bounding sphere including its maximum wind envelope.
// Stage 0 -> compute barrier -> stage 1 -> compute barrier -> stage 2;
// the caller must synchronize writes before the MultiMesh indirect draw.
// Host must allocate capacity >= count; saturating the writes is a safety net,
// NOT permission to drop visible instances.
layout(local_size_x = 64, local_size_y = 1, local_size_z = 1) in;

layout(set = 0, binding = 0, std430) readonly restrict buffer Source {
	uint words[];
} src;
layout(set = 0, binding = 1, std430) writeonly restrict buffer Compact {
	uint words[];
} dst;
layout(set = 0, binding = 2, std430) coherent restrict buffer Counter {
	uint visible;
} counter;
layout(set = 0, binding = 3, std430) writeonly restrict buffer Indirect {
	uint words[];
} draws;
layout(set = 0, binding = 4, std430) readonly restrict buffer Bounds {
	vec4 planes[12]; // n.xyz, d; inside iff dot(n, p) - d <= 0
	vec4 local_bound; // mesh-local sphere center and radius
} bounds;

layout(push_constant, std430) uniform Push {
	uint stage;
	uint count;
	uint capacity;
	uint surface_count;
	uint view_mask; // 1: main, 2: mirror; 0: keep all (fail open).
	uint stride_floats; // 12 (+ optional 4 color and/or 4 custom floats).
	uint reserved0;
	uint reserved1;
} pc;

bool finite3(vec3 v) {
	return !any(isnan(v)) && !any(isinf(v));
}

bool finite1(float v) {
	return !isnan(v) && !isinf(v);
}

// A sphere in mesh space is an ellipsoid after the pose's full 3x3 basis.
// Its exact support along an arbitrary tile-space plane normal n is
// radius * length(transpose(basis) * n); unlike a max axis scale assumption,
// this stays conservative for nonuniform scale, shear and reflected poses.
bool in_frustum(uint first, vec4 row0, vec4 row1, vec4 row2, vec3 center, float radius) {
	for (uint p = first; p < first + 6u; ++p) {
		vec4 plane = bounds.planes[p];
		vec3 n = plane.xyz;
		if (!finite3(n) || !finite1(plane.w) || dot(n, n) <= 1e-20) {
			continue; // Bad plane is never used to reject a visible record.
		}
		float support = radius * length(n.x * row0.xyz + n.y * row1.xyz + n.z * row2.xyz);
		float sd = dot(n, center) - plane.w;
		// Protect on-plane and large-coordinate poses from float rounding.
		float eps = max(1e-4, 1e-5 * (abs(plane.w) + dot(abs(n), abs(center)) + support));
		if (finite1(sd) && finite1(support) && finite1(eps) && sd > support + eps) {
			return false;
		}
	}
	return true;
}

bool keep_pose(uint base_word) {
	uint mask = pc.view_mask & 3u;
	if (mask == 0u) {
		return true;
	}
	// MultiMesh TRANSFORM_3D is three contiguous rows [basis.row, origin].
	// Use floats only for the visibility test, never for the output copy.
	vec4 row0 = uintBitsToFloat(uvec4(src.words[base_word], src.words[base_word + 1u], src.words[base_word + 2u], src.words[base_word + 3u]));
	vec4 row1 = uintBitsToFloat(uvec4(src.words[base_word + 4u], src.words[base_word + 5u], src.words[base_word + 6u], src.words[base_word + 7u]));
	vec4 row2 = uintBitsToFloat(uvec4(src.words[base_word + 8u], src.words[base_word + 9u], src.words[base_word + 10u], src.words[base_word + 11u]));
	vec3 c = bounds.local_bound.xyz;
	float r = bounds.local_bound.w;
	vec3 center = vec3(dot(row0.xyz, c) + row0.w, dot(row1.xyz, c) + row1.w, dot(row2.xyz, c) + row2.w);
	if (!finite3(row0.xyz) || !finite3(row1.xyz) || !finite3(row2.xyz) ||
		!finite3(c) || !finite3(center) || !finite1(r) || r < 0.0) {
		return true; // Caller validates inputs; malformed data fails open.
	}
	return ((mask & 1u) != 0u && in_frustum(0u, row0, row1, row2, center, r)) ||
		   ((mask & 2u) != 0u && in_frustum(6u, row0, row1, row2, center, r));
}

void main() {
	uint i = gl_GlobalInvocationID.x;
	uint stride = pc.stride_floats;
	bool valid_stride = stride == 12u || stride == 16u || stride == 20u;
	if (pc.stage == 0u) {
		if (i == 0u) {
			counter.visible = 0u;
		}
		return;
	}
	if (!valid_stride) {
		return; // Host does not create/dispatch unsupported layouts.
	}
	uint cap = min(pc.capacity, uint(dst.words.length()) / stride);
	if (pc.stage == 1u) {
		uint n = min(pc.count, uint(src.words.length()) / stride);
		if (i >= n) {
			return;
		}
		uint base_word = i * stride;
		if (!keep_pose(base_word)) {
			return;
		}
		// Atomic append is unordered. Source record bits (including color/custom)
		// are identical; validate a multiset, not compact index order. Do not use
		// this path for materials with INSTANCE_ID-dependent or blended rendering.
		uint slot = atomicAdd(counter.visible, 1u);
		if (slot >= cap) {
			return;
		}
		uint to_word = slot * stride;
		for (uint j = 0u; j < stride; ++j) {
			dst.words[to_word + j] = src.words[base_word + j];
		}
	} else if (pc.stage == 2u) {
		// Indexed indirect ABI: indexCount, instanceCount, firstIndex,
		// vertexOffset, firstInstance. Only instanceCount changes.
		if (i < min(pc.surface_count, uint(draws.words.length()) / 5u)) {
			draws.words[i * 5u + 1u] = min(counter.visible, cap);
		}
	}
}
