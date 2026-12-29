#[compute]
#version 450

// B2 packed batch experiment. One descriptor set, one dispatch per stage:
// reset counters -> cull/compact all chunks -> finalize all batch commands.
// End the compute list before copying each batch's output segments into its
// stock Godot MultiMesh pose and indirect-command RIDs. No buffer readback.
// Host guarantees non-overlapping segments, capacity >= count, one work item
// for every 64 source poses, correct 12/16/20-float stride, and unchanged
// cell/LOD families. Only main-view ScanTree groups may use optional per-tree
// LOD; their complete L0/L1/L2 family must share identical source poses.
layout(local_size_x = 64, local_size_y = 1, local_size_z = 1) in;

struct Group {
	uvec4 range; // source word offset, output word offset, count, stride
	uvec4 draw;  // command word offset, surface count, view mask, capacity
	vec4 tile_row0;
	vec4 tile_row1;
	vec4 tile_row2;
	vec4 mesh_sphere; // mesh-local center.xyz and radius including WPO envelope
	vec4 lod; // min distance inclusive, max exclusive (<=0 unbounded), enabled, reserved
};

layout(set = 0, binding = 0, std430) readonly restrict buffer Source { uint words[]; } src;
layout(set = 0, binding = 1, std430) writeonly restrict buffer Compact { uint words[]; } dst;
layout(set = 0, binding = 2, std430) coherent restrict buffer Counters { uint visible[]; } counters;
layout(set = 0, binding = 3, std430) writeonly restrict buffer Indirect { uint words[]; } draws;
layout(set = 0, binding = 4, std430) readonly restrict buffer Groups { Group data[]; } groups;
layout(set = 0, binding = 5, std430) readonly restrict buffer WorkItems { uvec2 items[]; } work;
layout(set = 0, binding = 6, std430) readonly restrict buffer Views {
	vec4 world_planes[12]; // outward camera planes: dot(n,p)-d <= 0
	vec4 eye_world; // main camera position; used only by optional tree LOD
} views;

layout(push_constant, std430) uniform Push {
	uint stage;
	uint group_count;
	uint work_count;
	uint active_view_mask; // 1: main, 2: mirror
} pc;

// Each workgroup handles one 64-pose chunk of one batch, so the view-plane
// transform and one global counter reservation are amortized across the chunk.
shared vec4 tile_planes[12];
shared uint chunk_visible;
shared uint chunk_output;

bool finite1(float v) { return !isnan(v) && !isinf(v); }
bool finite3(vec3 v) { return !any(isnan(v)) && !any(isinf(v)); }
bool valid_stride(uint s) { return s == 12u || s == 16u || s == 20u; }

uint batch_capacity(Group g) {
	uint size = uint(dst.words.length());
	if (!valid_stride(g.range.w) || g.range.y > size) {
		return 0u;
	}
	return min(g.draw.w, (size - g.range.y) / g.range.w);
}

vec3 tile_origin(Group g) {
	return vec3(g.tile_row0.w, g.tile_row1.w, g.tile_row2.w);
}

bool in_frustum(uint first, vec4 row0, vec4 row1, vec4 row2, vec3 center, float radius) {
	for (uint i = first; i < first + 6u; ++i) {
		vec4 p = tile_planes[i];
		vec3 n = p.xyz;
		if (!finite3(n) || !finite1(p.w) || dot(n, n) <= 1e-20) {
			continue;
		}
		// Exact transformed-sphere support (works for nonuniform scale/shear).
		float support = radius * length(n.x * row0.xyz + n.y * row1.xyz + n.z * row2.xyz);
		float sd = dot(n, center) - p.w;
		float eps = max(1e-4, 1e-5 * (abs(p.w) + dot(abs(n), abs(center)) + support));
		if (finite1(sd) && finite1(support) && finite1(eps) && sd > support + eps) {
			return false;
		}
	}
	return true;
}

bool in_lod(Group g, vec3 source_root) {
	if (g.lod.z <= 0.5) {
		return true;
	}
	// The host validates the complete main-only L0/L1/L2 family. Half-open
	// intervals [0,27), [27,92), [92,+infinity) partition all finite roots.
	// Do not apply a frustum epsilon to these exclusive LOD boundaries.
	vec3 root_world = vec3(dot(g.tile_row0.xyz, source_root) + g.tile_row0.w,
		dot(g.tile_row1.xyz, source_root) + g.tile_row1.w,
		dot(g.tile_row2.xyz, source_root) + g.tile_row2.w);
	vec3 delta = root_world - views.eye_world.xyz;
	float d2 = dot(delta, delta);
	float lo = g.lod.x;
	float hi = g.lod.y;
	if (!finite1(d2) || !finite1(lo) || !finite1(hi) || lo < 0.0 || (hi > 0.0 && hi <= lo)) {
		return true; // Invalid inputs must be declined by the host before dispatch.
	}
	return d2 >= lo * lo && (hi <= 0.0 || d2 < hi * hi);
}

bool keep_pose(Group g, uint base_word) {
	// Raw source words are interpreted as floats ONLY for visibility.
	vec4 row0 = uintBitsToFloat(uvec4(src.words[base_word], src.words[base_word+1u], src.words[base_word+2u], src.words[base_word+3u]));
	vec4 row1 = uintBitsToFloat(uvec4(src.words[base_word+4u], src.words[base_word+5u], src.words[base_word+6u], src.words[base_word+7u]));
	vec4 row2 = uintBitsToFloat(uvec4(src.words[base_word+8u], src.words[base_word+9u], src.words[base_word+10u], src.words[base_word+11u]));
	vec3 source_root = vec3(row0.w, row1.w, row2.w);
	if (!in_lod(g, source_root)) {
		return false;
	}
	uint mask = g.draw.z & pc.active_view_mask & 3u;
	if (mask == 0u) {
		return true; // No applicable camera; preserve source visibility.
	}
	vec3 c = g.mesh_sphere.xyz;
	float radius = g.mesh_sphere.w;
	vec3 center = vec3(dot(row0.xyz, c) + row0.w, dot(row1.xyz, c) + row1.w, dot(row2.xyz, c) + row2.w);
	if (!finite3(row0.xyz) || !finite3(row1.xyz) || !finite3(row2.xyz) ||
		!finite3(c) || !finite3(center) || !finite1(radius) || radius < 0.0) {
		return true;
	}
	return ((mask & 1u) != 0u && in_frustum(0u, row0, row1, row2, center, radius)) ||
		   ((mask & 2u) != 0u && in_frustum(6u, row0, row1, row2, center, radius));
}

void main() {
	uint index = gl_GlobalInvocationID.x;
	uint group_limit = min(pc.group_count, min(uint(groups.data.length()), uint(counters.visible.length())));
	if (pc.stage == 0u) {
		if (index < group_limit) {
			counters.visible[index] = 0u;
		}
		return;
	}
	if (pc.stage == 2u) {
		if (index < group_limit) {
			Group g = groups.data[index];
			uint size = uint(draws.words.length());
			// Preserve indexCount/firstIndex/vertexOffset/firstInstance from
			// the command template; only update instanceCount on all surfaces.
			if (g.draw.x <= size) {
				uint surfaces = min(g.draw.y, (size - g.draw.x) / 5u);
				uint count = min(counters.visible[index], batch_capacity(g));
				for (uint s = 0u; s < surfaces; ++s) {
					draws.words[g.draw.x + s*5u + 1u] = count;
				}
			}
		}
		return;
	}
	if (pc.stage != 1u || gl_WorkGroupID.x >= min(pc.work_count, uint(work.items.length()))) {
		return;
	}
	uvec2 item = work.items[gl_WorkGroupID.x];
	uint gid = item.x;
	if (gid >= group_limit) {
		return; // Uniform across the whole workgroup.
	}
	Group g = groups.data[gid];
	uint stride = g.range.w;
	uint src_size = uint(src.words.length());
	if (!valid_stride(stride) || g.range.x > src_size) {
		return; // Uniform across the whole workgroup.
	}
	uint lane = gl_LocalInvocationID.x;
	if (lane == 0u) {
		chunk_visible = 0u;
	}
	if (lane < 12u) {
		vec4 p = views.world_planes[lane];
		vec3 n = p.xyz;
		vec3 local_n = n.x * g.tile_row0.xyz + n.y * g.tile_row1.xyz + n.z * g.tile_row2.xyz;
		tile_planes[lane] = vec4(local_n, p.w - dot(n, tile_origin(g)));
	}
	memoryBarrierShared();
	barrier();

	// No lane may exit between these barriers, even in a partial last chunk.
	uint source_count = min(g.range.z, (src_size - g.range.x) / stride);
	bool selected = false;
	uint src_word = 0u;
	uint local_slot = 0u;
	if (item.y < source_count && lane < source_count - item.y) {
		src_word = g.range.x + (item.y + lane) * stride;
		selected = keep_pose(g, src_word);
		if (selected) {
			local_slot = atomicAdd(chunk_visible, 1u);
		}
	}
	memoryBarrierShared();
	barrier();
	if (lane == 0u) {
		chunk_output = chunk_visible == 0u ? 0u : atomicAdd(counters.visible[gid], chunk_visible);
	}
	memoryBarrierShared();
	barrier();

	// Unordered atomic compaction; compare multisets, not instance indices.
	// Host excludes blending, INSTANCE_ID-dependent, motion-vector targets.
	if (selected && chunk_output + local_slot < batch_capacity(g)) {
		uint dst_word = g.range.y + (chunk_output + local_slot) * stride;
		for (uint j = 0u; j < stride; ++j) {
			dst.words[dst_word + j] = src.words[src_word + j];
		}
	}
}
