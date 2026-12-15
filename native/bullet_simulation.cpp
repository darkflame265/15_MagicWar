#include "legion_movement.hpp"
#include "legion_sprite_buffer.hpp"
#include "army_spatial_grid.hpp"
#include "army_queries.hpp"
#include "army_simulation.hpp"
#include "battle_world.hpp"
#include "retained_troop_renderer.hpp"
#include "unified_troop_renderer.hpp"
#include "skeleton_runtime.hpp"
#include "independent_battle_host.hpp"
#include "campaign_director.hpp"
#include "campaign_resident_world.hpp"
#include "campaign_melee_world.hpp"
#include "projectile_contact_kernel.hpp"
#include "shield_impact_render.hpp"
#include "village_actor_packet.hpp"
#include "scenery_candidate_index.hpp"

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/classes/geometry2d.hpp>
#include <godot_cpp/classes/image.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector4_array.hpp>

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#ifdef _MSC_VER
#include <intrin.h>
#endif
#include <limits>
#include <vector>

using namespace godot;

namespace {
int64_t ward_parallel_batches=0;
int64_t ward_serial_batches=0;
int64_t ward_candidate_checks=0;
int64_t ward_victim_parallel=0, ward_victim_serial=0, ward_score_parallel=0, ward_score_serial=0;
constexpr int capacity = 24000;
constexpr int stride = 12;
constexpr float bullet_radius = ProjectileContact::bullet_radius;
constexpr float default_body_radius = 14.0f;
constexpr float infinity = std::numeric_limits<float>::infinity();
constexpr int columns = 60;
constexpr int rows = 40;
static_assert(columns > 0 && columns < 64, "row occupancy must fit in one word");
inline int first_set_column(uint64_t bits){
#ifdef _MSC_VER
	unsigned long index;
	_BitScanForward64(&index,bits);
	return static_cast<int>(index);
#else
	return __builtin_ctzll(bits);
#endif
}
constexpr float cell_size = 64.0f;
constexpr int player_shield_impact = 10;
constexpr int boss_shield_impact = 11;
constexpr float guided_turn_speed = 8.73f;
constexpr int arcane_bolt = 5;
constexpr int arcane_chain_source = 6;
constexpr int arcane_chain_bolt = 7;
constexpr int arcane_shell = 11;
constexpr int arcane_shell_relay = 19;
constexpr int arcane_shell_end = 23;
constexpr int boss_rain = 24;
constexpr int boss_orb = 25;
constexpr int boss_crystal = 26;
constexpr int boss_blade = 27;
constexpr int boss_sanctuary = 28;
constexpr int boss_ring = 29;
constexpr int boss_wall = 30;

bool is_boss_projectile(int team, int kind) {
	return team == 1 && kind >= boss_rain && kind <= boss_wall;
}

bool is_arcane_shell(int kind) {
	return kind >= arcane_shell && kind < arcane_shell_end;
}

struct Bullet {
	Vector2 position;
	Vector2 previous;
	Vector2 velocity;
	float life;
	float damage;
	int team;
	uint64_t serial;
	int kind;
	int64_t guidance_target = 0;
	bool retarget_available = false;
	int64_t excluded_body = 0;
	bool player_owned = false;
	Vector3 range_circle;
	int army_contribution = 0;
	int target = -1;
	float hit_fraction = 0.0f;
	bool blocked = false;
};

// Palette, dimensions and atlas selection depend only on team/kind.
// Positions and velocity remain simulation-owned; guided shots still rotate
// using the current velocity, with the exact previous normalization formula.
struct ProjectileRenderStyle {
 std::array<float,stride> row{};
 float length=1,width=1;
 bool oriented=false;
};
inline ProjectileRenderStyle projectile_style(bool friendly,int kind,Vector2 velocity){
 ProjectileRenderStyle style;
	const bool arcane = kind == arcane_bolt || kind == arcane_chain_source || kind == arcane_chain_bolt;
	const bool mage_orb=kind==31||kind==32;
	const float red = friendly && kind != 2 ? 0.28f : 1.0f;
	const float blue = friendly ? 1.0f : 0.40f;
	const float size = mage_orb ? 1.15f : kind == 2 ? 1.7f : (kind == 1 ? 1.3f : 1.0f);
	const bool streak = kind == 3 || kind == 4;
	const bool shell = is_arcane_shell(kind);
	const float shell_rank = shell ? static_cast<float>((kind - arcane_shell) % 4) : 0.0f;
	const bool blade = !friendly && kind == boss_blade;
	style.oriented=streak||arcane||shell||blade;
	const Vector2 axis = (streak || arcane || shell || blade) ? velocity.normalized() : Vector2(1, 0);
	const float length = kind==3 ? 34.0f/10.5f : blade ? 4.6f : shell ? 3.0f + 0.44f * shell_rank : (arcane ? 2.65f : (streak ? 1.8f : size));
	const float width = kind==3 ? 10.0f/10.5f : blade ? 3.1f : shell ? 1.72f + 0.39f * shell_rank : (arcane ? 1.02f : (streak ? 0.38f : size));
	style.length=length;style.width=width;
	const bool crystal = kind == boss_crystal || kind == boss_sanctuary || kind == boss_wall;
	const bool boss_bullet = !friendly && ((kind >= boss_rain && kind <= boss_crystal) || kind == boss_sanctuary || kind == boss_ring || kind == boss_wall);
	const float atlas_tile = boss_bullet ? (crystal ? 7.0f : 6.0f) : (shell ? 2.0f + shell_rank : (arcane ? 1.0f : 0.0f));
	style.row = {axis.x * length, -axis.y * width, 0, 0, axis.y * length, axis.x * width, 0, 0,
		boss_bullet ? (kind == boss_wall ? 0.075f : kind == boss_sanctuary ? 0.627f : kind == boss_crystal ? 0.196f : kind == boss_rain ? 0.76f : 1.0f) : (shell ? 1.0f : (arcane ? 0.94f : (kind == 4 ? 1.0f : red))),
		boss_bullet ? (kind == boss_wall ? 0.851f : kind == boss_sanctuary ? 0.267f : kind == boss_crystal ? 0.541f : kind == boss_ring ? 0.514f : kind == boss_orb ? 0.090f : 0.26f) : (shell ? 1.0f : (arcane ? 0.82f : (kind == 1 ? 0.50f : 0.85f))),
		boss_bullet ? (kind == boss_wall ? 0.694f : kind == boss_sanctuary ? 0.961f : kind == boss_ring ? 0.110f : kind == boss_orb ? 0.235f : 1.0f) : (shell ? 1.0f : (kind == 4 ? 0.18f : blue)), kind==3 ? (friendly?0.9375f:0.8125f) : blade ? 0.0625f : 1.0f - atlas_tile * 0.125f};
 if(mage_orb){style.row[8]=kind==32?.25f:.72f;style.row[9]=kind==32?.82f:.48f;style.row[10]=kind==32?.65f:.96f;}
 return style;
}
constexpr int projectile_style_kinds=33;
inline const auto& projectile_styles(){
 static const auto styles=[](){
  std::array<std::array<ProjectileRenderStyle,projectile_style_kinds>,2> table{};
  for(int team=0;team<2;++team)for(int kind=0;kind<projectile_style_kinds;++kind)
   table[team][kind]=projectile_style(team==0,kind,Vector2(1,0));
  return table;
 }();
 return styles;
}
inline void projectile_render_positions(const Bullet& bullet,float* out,float* old){
 out[3]=bullet.position.x;out[7]=bullet.position.y;
 std::copy_n(out,stride,old);
 old[3]=bullet.previous.x;old[7]=bullet.previous.y;
}

float range_limited_duration(const Bullet &bullet, float duration) {
	if (bullet.range_circle.z <= 0.0) {
		return duration;
	}
	const Vector2 center(bullet.range_circle.x, bullet.range_circle.y);
	const Vector2 offset = bullet.position - center;
	const Vector2 step = bullet.velocity * duration;
	const double radius_squared = bullet.range_circle.z * bullet.range_circle.z;
	if ((offset + step).length_squared() <= radius_squared) {
		return duration;
	}
	const double a = step.length_squared();
	const double b = offset.dot(step);
	const double c = offset.length_squared() - radius_squared;
	const double exit = a > 0.0 && c <= 0.0 ? (std::sqrt(std::max(0.0, b * b - a * c)) - b) / a : 0.0;
	return duration * std::clamp(exit, 0.0, 1.0);
}

struct WallSegment {
	Vector2 start;
	Vector2 end;
	Vector2 axis;
	Vector2 normal;
	float length;
};

struct Wall {
	Vector2 low;
	Vector2 high;
	int first;
	int end;
	float hp;
	float marked_absorbed;
	int team;
};

// All four supported projectile categories share the original collision policy.
inline bool wall_eligible(const Bullet &bullet,const Wall &wall){
	return !(wall.team==bullet.team || (is_boss_projectile(bullet.team,bullet.kind) && wall.team<0) ||
		(bullet.team==0 && bullet.player_owned && wall.team==-2));
}
inline int wall_category(const Bullet &bullet){
	if(bullet.team==0)return bullet.player_owned?1:0;
	if(bullet.team==1)return is_boss_projectile(bullet.team,bullet.kind)?3:2;
	return -1;
}

struct Contact {
	float time;
	int bullet;
	int wall;
	int segment;
};

struct Impact {
	Vector2 point;
	Vector2 axis;
	int kind;
	int target;
};

int cell_x(float x) {
	return std::clamp(static_cast<int>(std::floor(x / cell_size)) + 4, 0, columns - 1);
}

int cell_y(float y) {
	return std::clamp(static_cast<int>(std::floor(y / cell_size)) + 4, 0, rows - 1);
}
// The new wall index also accepts off-field authored bounds. Clamp before
// integer conversion, so very remote finite coordinates cannot overflow.
int wall_row(float y){
 if(y<=-4.f*cell_size)return 0;
 if(y>=float(rows-5)*cell_size)return rows-1;
 return cell_y(y);
}

float circle_contact(Vector2 from, Vector2 travel, Vector2 center, float radius) {
	return ProjectileContact::circle(from,travel,center,radius);
}

// Conservative swept shield envelope, not a replacement collision test.
// Keep the original floating-point quadratic for long/abnormal sweeps.
// In the ordinary bounded domain the 4 px guard is deliberately much
// larger than float roundoff (including relative motion and tangent roots).
struct ShieldSweepBounds {
 Vector2 low,high;
 bool enabled=false;
 ShieldSweepBounds(bool use,Vector2 start,Vector2 end,float radius,float delta){
  const Vector2 motion=end-start;
  enabled=use&&delta>0&&std::isfinite(delta)&&radius>=0&&radius<=512&&
   std::abs(start.x)<=16384&&std::abs(start.y)<=16384&&std::abs(end.x)<=16384&&std::abs(end.y)<=16384&&
   std::abs(motion.x)<=256&&std::abs(motion.y)<=256;
  if(enabled){const Vector2 pad(radius+4,radius+4);low=start.min(end)-pad;high=start.max(end)+pad;}
 }
 bool rejects(Vector2 sweep_low,Vector2 sweep_high,Vector2 travel,float duration,float delta)const{
  if(!enabled||!(sweep_high.x<low.x||sweep_low.x>high.x||sweep_high.y<low.y||sweep_low.y>high.y))return false;
  return duration>=0&&duration<=delta&&std::abs(travel.x)<=256&&std::abs(travel.y)<=256&&
   sweep_low.x>=-16384&&sweep_low.y>=-16384&&sweep_high.x<=16384&&sweep_high.y<=16384;
 }
};
float shield_circle_terms(Vector2 travel,float c,float b){
 const float a=travel.length_squared();
 const float inf=std::numeric_limits<float>::infinity();
 if(a==0||b>=0)return inf;
 const float discriminant=b*b-a*c;
 if(discriminant<0)return inf;
 const float t=(-b-std::sqrt(discriminant))/a;
 return t<=1?t:inf;
}

float wall_contact(Vector2 from, Vector2 travel, const WallSegment &wall, float radius) {
	return ProjectileContact::capsule(from, travel, wall.start, wall.end, wall.axis, wall.normal, wall.length, radius);
}
}

class BulletSimulation : public RefCounted {
	GDCLASS(BulletSimulation, RefCounted)

	bool count_operations=false;
	bool use_wall_filtering=true;
	bool use_touched_grid=true;
	bool use_sparse_grid=true;
	bool use_row_span=true;
	bool reuse_inserted_row_span=true;
	bool reuse_shield_direction=true;
	uint64_t shield_direction_builds=0,shield_direction_hits=0;
	bool use_body_bounds=true;
	uint64_t body_bounds_builds=0,body_bounds_queries=0,body_bounds_rejected=0;
	// Explicit test-only peer; production never runs a duplicate simulation.
	Ref<BulletSimulation> collision_probe;
	uint64_t collision_probe_ticks=0,collision_probe_mismatches=0;
	bool collision_probe_reverse=false;
	Rect2 arrow_field;
	bool use_wall_rows=true;
	bool reuse_shield_terms=true;
	bool use_shield_bounds=true;
	uint64_t shield_bounds_queries[2]={},shield_bounds_rejects[2]={};
	uint64_t shield_term_reuses=0;
	uint64_t wall_row_build_writes=0,wall_row_queries=0,wall_row_rejected=0,wall_row_skipped=0;

	uint64_t span_prepass_reads=0,span_queries=0,span_skipped_rows=0;
	std::array<std::vector<int>,4> eligible_walls;
	struct OperationCounts {
		int64_t ticks=0;
		int64_t bullet_visits=0;
		int64_t grid_clears=0;
		int64_t grid_inserts=0;
		int64_t grid_touch_checks=0;
		int64_t grid_touch_records=0;
		int64_t grid_cell_visits=0;
		int64_t grid_mask_resets=0;
		int64_t grid_mask_writes=0;
		int64_t grid_row_queries=0;
		int64_t body_candidates=0;
		int64_t body_bounds_passes=0;
		int64_t body_tests=0;
		int64_t directional_shield_tests=0;
		int64_t wall_candidates=0;
		int64_t wall_filter_checks=0;
		int64_t wall_filter_entries=0;
		int64_t wall_filter_builds=0;
		int64_t wall_list_queries=0;
		int64_t wall_bounds_passes=0;
		int64_t wall_segment_tests=0;
		int64_t boss_shield_candidates=0;
		int64_t boss_shield_circle_tests=0;
		int64_t player_shield_candidates=0;
		int64_t player_shield_circle_tests=0;
		int64_t contacts_queued=0;
		int64_t contact_sort_comparisons=0;
		int64_t contact_resolutions=0;
		int64_t removal_visits=0;
		int64_t removed=0;
	} operation_counts;
	bool work_profiling=false;
	bool use_projectile_style_table=true;
	bool use_render_buffer_pool=true;
	mutable bool render_buffer_pool_suspended=false;
	// Keep a small ring of engine-owned arrays. ptrw() honours PackedArray
	// copy-on-write when a renderer/diagnostic still holds a submitted packet.
	struct RenderBufferPair {
		PackedFloat32Array current,previous;
		int initialized_capacity=-1,previous_live=0;
	};
	mutable std::array<RenderBufferPair,3> render_buffer_pool;
	mutable size_t render_buffer_slot=0;
	mutable uint64_t buffer_resize_calls=0,buffer_storage_reuses=0,buffer_cow_relocations=0,buffer_tail_rows_written=0;

	ThreadWork::Totals projectile_work;
	mutable ThreadWork::Totals buffer_work;
	mutable uint64_t buffer_calls=0,buffer_live_rows=0,buffer_capacity_rows=0,buffer_bytes=0;

	std::vector<Bullet> bullets;
	std::vector<Wall> walls;
	std::vector<WallSegment> segments;
	std::vector<Contact> contacts;
	std::array<Impact, 64> impacts;
	size_t impact_count = 0;
	PackedVector4Array chain_hits;
	PackedVector2Array chain_velocities;
	PackedVector4Array chain_trails;
	PackedVector2Array chain_arrivals;
	PackedFloat32Array player_damage;
	PackedFloat32Array arcane_direct_damage;
	PackedVector4Array shell_hits;
	PackedVector4Array shell_profiles;

	void record_shell_hit(const Bullet &bullet, Vector2 point, int body) {
		shell_hits.append(Vector4(point.x, point.y, body, bullet.damage));
		shell_profiles.append(Vector4(bullet.velocity.x, bullet.velocity.y, bullet.kind, 0.0f));
	}

	void record_impact(Vector2 point, Vector2 axis, int kind, int target) {
		if (impact_count < impacts.size()) {
			impacts[impact_count++] = {point, axis, kind, target};
		} else if ((kind >= 2 && kind <= 4) || kind == 7) {
			for (auto &impact : impacts) {
				if (impact.kind < kind || impact.kind == 5) {
					impact = {point, axis, kind, target};
					break;
				}
			}
		}
	}
	float largest_player_hit = 0.0f;
	std::array<std::vector<int>, columns * rows * 2> grid;
	// Bounded list: each occupied cell appears exactly once. No allocation
	// per tick; keep prior indices until the next actual grid rebuild.
	std::array<int, columns * rows * 2> touched_cells;
	size_t touched_count=0;
	std::array<uint64_t,rows*2> occupied_rows{};
	uint64_t next_serial = 0;
	uint64_t stress_sequence = 0;

protected:
	static void _bind_methods() {
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("campaign_director_spacing","positions","phase"), &BulletSimulation::campaign_director_spacing);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("campaign_director_integrate","positions","velocities","requests","separation","delta"), &BulletSimulation::campaign_director_integrate);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("campaign_director_flow","origins","goals","clearance","bounds","edges"), &BulletSimulation::campaign_director_flow);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("campaign_director_plan","positions","meta","bounds"), &BulletSimulation::campaign_director_plan);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("reset_ward_counters"), &BulletSimulation::reset_ward_counters);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("ward_counters"), &BulletSimulation::ward_counters);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("ward_victims", "rays", "timing", "positions", "motions", "shape", "candidates", "offsets", "facing_dot", "shield_reduction", "workers"), &BulletSimulation::ward_victims);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("ward_uncovered", "rays", "times", "powers", "points", "offsets", "wall_times", "motions", "now", "radius"), &BulletSimulation::ward_uncovered);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("ward_options", "geometry", "casters", "span", "depth", "reach", "lead"), &BulletSimulation::ward_options);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("ward_score_batch", "rays", "times", "data", "victims", "health", "curves", "motions", "deploy", "now", "radius", "hp", "window", "lane", "outer", "workers"), &BulletSimulation::ward_score_batch);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("ward_score", "rays", "times", "data", "victims", "health", "points", "deploy", "now", "velocity", "radius", "hp", "window", "lane", "outer"), &BulletSimulation::ward_score);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("ward_contacts", "rays", "times", "points", "deploy", "expires", "now", "velocity", "radius"), &BulletSimulation::ward_contacts);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("polyline_contact", "from", "to", "points", "radius"), &BulletSimulation::polyline_contact);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("scenery_candidates", "points", "bounds", "depth"), &BulletSimulation::scenery_candidates);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("trace_shield_impacts", "ripples", "center", "radius", "now", "life", "ink", "enhanced", "hexagon", "edge", "offsets"), &ShieldImpactRender::trace);
		ClassDB::bind_method(D_METHOD("set_sparse_grid","enabled"), &BulletSimulation::set_sparse_grid);
		ClassDB::bind_method(D_METHOD("set_row_span","enabled"), &BulletSimulation::set_row_span);
		ClassDB::bind_method(D_METHOD("set_inserted_row_span","enabled"), &BulletSimulation::set_inserted_row_span);
		ClassDB::bind_method(D_METHOD("set_shield_direction_reuse","enabled"), &BulletSimulation::set_shield_direction_reuse);
		ClassDB::bind_method(D_METHOD("shield_direction_statistics"), &BulletSimulation::shield_direction_statistics);
		ClassDB::bind_method(D_METHOD("set_body_bounds","enabled"), &BulletSimulation::set_body_bounds);
		ClassDB::bind_method(D_METHOD("body_bounds_enabled"), &BulletSimulation::body_bounds_enabled);
		ClassDB::bind_method(D_METHOD("body_bounds_statistics"), &BulletSimulation::body_bounds_statistics);
		ClassDB::bind_method(D_METHOD("set_collision_probe","peer","reverse"), &BulletSimulation::set_collision_probe);
		ClassDB::bind_method(D_METHOD("collision_probe_statistics"), &BulletSimulation::collision_probe_statistics);
		ClassDB::bind_method(D_METHOD("set_wall_rows","enabled"), &BulletSimulation::set_wall_rows);
		ClassDB::bind_method(D_METHOD("wall_row_statistics"), &BulletSimulation::wall_row_statistics);
		ClassDB::bind_method(D_METHOD("set_shield_term_reuse","enabled"), &BulletSimulation::set_shield_term_reuse);
		ClassDB::bind_method(D_METHOD("set_shield_bounds","enabled"), &BulletSimulation::set_shield_bounds);
		ClassDB::bind_method(D_METHOD("shield_bounds_enabled"), &BulletSimulation::shield_bounds_enabled);
		ClassDB::bind_method(D_METHOD("shield_bounds_statistics"), &BulletSimulation::shield_bounds_statistics);
		ClassDB::bind_method(D_METHOD("shield_term_reuse_count"), &BulletSimulation::shield_term_reuse_count);
		ClassDB::bind_method(D_METHOD("row_span_statistics"), &BulletSimulation::row_span_statistics);
		ClassDB::bind_method(D_METHOD("set_touched_grid","enabled"), &BulletSimulation::set_touched_grid);
		ClassDB::bind_method(D_METHOD("set_wall_filtering","enabled"), &BulletSimulation::set_wall_filtering);
		ClassDB::bind_method(D_METHOD("set_operation_counting","enabled"), &BulletSimulation::set_operation_counting);
		ClassDB::bind_method(D_METHOD("operation_statistics"), &BulletSimulation::operation_statistics);
		ClassDB::bind_method(D_METHOD("set_work_profiling","enabled"), &BulletSimulation::set_work_profiling);
		ClassDB::bind_method(D_METHOD("work_statistics"), &BulletSimulation::work_statistics);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("trace_shield_impact_meshes","ripples","center","radius","now","life","ink","enhanced","hexagon","edge","offsets"), &ShieldImpactRender::trace_mesh);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("draw_shield_impact_meshes","canvas","item","ripples","center","radius","now","life","ink","enhanced","hexagon","edge","offsets","fill","rim"), &ShieldImpactRender::submit_mesh);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("draw_shield_impacts", "canvas", "item", "ripples", "center", "radius", "now", "life", "ink", "enhanced", "hexagon", "edge", "offsets"), &ShieldImpactRender::submit);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("scenery_resolve_batch","points","bounds","depths","visible","descriptors","player"), &BulletSimulation::scenery_resolve_batch);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("scenery_candidate_batch", "points", "bounds", "depths", "visible"), &BulletSimulation::scenery_candidate_batch);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("route_minimum_index","costs","heuristic","visited","first","end","best"), &BulletSimulation::route_minimum_index);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("route_link_candidates","nodes","costs","visited","current","first","end"), &BulletSimulation::route_link_candidates);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("prepare_footprint_edges","closed"), &BulletSimulation::prepare_footprint_edges);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("clear_prepared_footprint_sweep","from","to","radius","sweep","keys","bounds","polygons","closed","prepared"), &BulletSimulation::clear_prepared_footprint_sweep);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("profile_prepared_footprint_sweep","from","to","radius","sweep","keys","bounds","polygons","closed","prepared"), &BulletSimulation::profile_prepared_footprint_sweep);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("profile_footprint_sweep", "from", "to", "radius", "sweep", "keys", "bounds", "polygons", "closed"), &BulletSimulation::profile_footprint_sweep);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("clear_footprint_sweep", "from", "to", "radius", "sweep", "keys", "bounds", "polygons", "closed"), &BulletSimulation::clear_footprint_sweep);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("screen_contact", "from", "to", "a", "b", "radius"), &BulletSimulation::screen_contact);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("body_contact", "from", "to", "center", "radius"), &BulletSimulation::body_contact);
		ClassDB::bind_static_method("BulletSimulation", D_METHOD("shield_contact", "from", "to", "center", "facing"), &BulletSimulation::shield_contact);
		ClassDB::bind_method(D_METHOD("clear"), &BulletSimulation::clear);
		ClassDB::bind_method(D_METHOD("get_count"), &BulletSimulation::get_count);
		ClassDB::bind_method(D_METHOD("spawn", "position", "velocity", "team", "damage", "life", "kind", "guidance_target", "retarget", "excluded_body", "player_owned", "range_circle", "army_contribution"), &BulletSimulation::spawn, DEFVAL(0), DEFVAL(false), DEFVAL(0), DEFVAL(false), DEFVAL(Vector3()), DEFVAL(0));
		ClassDB::bind_method(D_METHOD("get_army_participation"), &BulletSimulation::get_army_participation);
		ClassDB::bind_method(D_METHOD("advance", "delta", "bodies", "endpoints", "wall_data", "wall_half_width", "bounds", "units", "collect_impacts", "body_radii", "moving_shield", "guidance", "retargets", "body_ids", "defensive_contributions", "player_dash_time", "boss_shield"), &BulletSimulation::advance, DEFVAL(PackedVector4Array()), DEFVAL(Dictionary()), DEFVAL(Dictionary()), DEFVAL(PackedInt64Array()), DEFVAL(PackedInt32Array()), DEFVAL(0.0f), DEFVAL(PackedVector4Array()));
		ClassDB::bind_method(D_METHOD("guidance_requests", "lost"), &BulletSimulation::guidance_requests);
		ClassDB::bind_method(D_METHOD("get_arcane_direct_damage"), &BulletSimulation::get_arcane_direct_damage);
		ClassDB::bind_method(D_METHOD("get_shell_hits"), &BulletSimulation::get_shell_hits);
		ClassDB::bind_method(D_METHOD("get_shell_profiles"), &BulletSimulation::get_shell_profiles);
		ClassDB::bind_method(D_METHOD("get_player_damage"), &BulletSimulation::get_player_damage);
		ClassDB::bind_method(D_METHOD("get_largest_player_hit"), &BulletSimulation::get_largest_player_hit);
		ClassDB::bind_method(D_METHOD("get_impacts"), &BulletSimulation::get_impacts);
		ClassDB::bind_method(D_METHOD("get_chain_hits"), &BulletSimulation::get_chain_hits);
		ClassDB::bind_method(D_METHOD("get_chain_velocities"), &BulletSimulation::get_chain_velocities);
		ClassDB::bind_method(D_METHOD("get_chain_trails"), &BulletSimulation::get_chain_trails);
		ClassDB::bind_method(D_METHOD("get_chain_arrivals"), &BulletSimulation::get_chain_arrivals);
		ClassDB::bind_method(D_METHOD("count_incoming", "center", "radius", "team", "seconds", "body_id", "limit", "prioritize_player"), &BulletSimulation::count_incoming, DEFVAL(false));
		ClassDB::bind_method(D_METHOD("incoming_direction", "center", "team"), &BulletSimulation::incoming_direction);
		ClassDB::bind_method(D_METHOD("nearby_projectile_tracks", "center", "radius", "team", "seconds", "body_id"), &BulletSimulation::nearby_projectile_tracks);
		ClassDB::bind_method(D_METHOD("replenish_stress", "visible"), &BulletSimulation::replenish_stress);
		ClassDB::bind_method(D_METHOD("render_buffers", "instance_capacity", "pool_policy"), &BulletSimulation::render_buffers, DEFVAL(-1));
		ClassDB::bind_method(D_METHOD("set_projectile_style_table","enabled"), &BulletSimulation::set_projectile_style_table);
		ClassDB::bind_method(D_METHOD("set_arrow_field","field"), &BulletSimulation::set_arrow_field);
		ClassDB::bind_method(D_METHOD("projectile_style_table_enabled"), &BulletSimulation::projectile_style_table_enabled);
		ClassDB::bind_method(D_METHOD("set_render_buffer_pool","enabled"), &BulletSimulation::set_render_buffer_pool);
		ClassDB::bind_method(D_METHOD("render_buffer_pool_enabled"), &BulletSimulation::render_buffer_pool_enabled);
		ClassDB::bind_method(D_METHOD("render_buffer_pool_active"), &BulletSimulation::render_buffer_pool_active);
		ClassDB::bind_method(D_METHOD("release_render_buffer_pool"), &BulletSimulation::release_render_buffer_pool);
	}

public:
	static PackedVector2Array campaign_director_spacing(const PackedVector2Array &p,int phase){return CampaignDirector::spacing(p,phase);}
	static PackedVector4Array campaign_director_integrate(const PackedVector2Array &p,const PackedVector2Array &v,const PackedVector4Array &r,const PackedVector2Array &s,double dt){return CampaignDirector::integrate(p,v,r,s,dt);}
	static PackedVector2Array campaign_director_flow(const PackedVector2Array &p,const PackedVector2Array &g,const PackedFloat64Array &r,Rect2 bounds,const PackedVector2Array &edges){return CampaignDirector::flow(p,g,r,bounds,edges);}
	static PackedInt32Array campaign_director_plan(const PackedVector2Array &positions,const PackedVector4Array &meta,Rect2 bounds){return CampaignDirector::plan(positions,meta,bounds);}
	BulletSimulation() {
		bullets.reserve(capacity);
		walls.reserve(4);
		segments.reserve(32);
		contacts.reserve(capacity);
	}

	int army_participation = 0;
	int get_army_participation() const { return army_participation; }

	void clear() {
		release_render_buffer_pool();
		bullets.clear();
		impact_count = 0;
		chain_hits.clear();
		chain_velocities.clear();
		chain_trails.clear();
		chain_arrivals.clear();
		player_damage.clear();
		arcane_direct_damage.clear();
		shell_hits.clear();
		shell_profiles.clear();
		next_serial = 0;
		stress_sequence = 0;
	}

	int get_count() const {
		return static_cast<int>(bullets.size());
	}

	void spawn(Vector2 position, Vector2 velocity, int team, float damage, float life, int kind = 0, int64_t guidance_target = 0, bool retarget = false, int64_t excluded_body = 0, bool player_owned = false, Vector3 range_circle = Vector3(), int army_contribution = 0) {
		if (bullets.size() < capacity) {
			bullets.push_back({position, position, velocity, life, std::max(0.0f, std::round(damage)), team, next_serial++, kind, guidance_target, retarget, excluded_body, player_owned, range_circle, army_contribution});
		}
	}

	Dictionary guidance_requests(const Dictionary &lost) const {
		Dictionary requests;
		for (const Bullet &bullet : bullets) {
			if (bullet.retarget_available && lost.has(bullet.guidance_target)) {
				const Vector4 flight(bullet.position.x, bullet.position.y, bullet.velocity.length(), bullet.life);
				if (bullet.range_circle.z > 0.0) {
					Array bounded;
					bounded.push_back(flight);
					bounded.push_back(bullet.range_circle);
					requests[bullet.serial] = bounded;
				} else {
					requests[bullet.serial] = flight;
				}
			}
		}
		return requests;
	}

	static float screen_contact(Vector2 from, Vector2 to, Vector2 a, Vector2 b, float radius) {
		const float length = a.distance_to(b);
		if (length <= 0.0001f) return circle_contact(from, to - from, a, radius);
		const Vector2 axis = (b - a) / length;
		return wall_contact(from, to - from, {a, b, axis, axis.orthogonal(), length}, radius);
	}

	// Same collision routine and segment order as the GDScript ward planner.
	static float polyline_contact(Vector2 from, Vector2 to, const PackedVector2Array &points, float radius) {
		float first = infinity;
		for (int i = 1; i < points.size(); ++i)
			first = std::min(first, screen_contact(from, to, points[i-1], points[i], radius));
		return first;
	}

	// Preserve the GDScript broad phase, Godot endpoint containment and
	// original segment contact kernel. Only cross the script boundary once.
	static PackedVector2Array scenery_candidates(const PackedVector2Array &points, Rect2 bounds, double depth) {
		PackedVector2Array result;
		for (int64_t i = 0; i < points.size(); ++i) {
			const Vector2 point = points[i];
			if (point.y < depth && bounds.has_point(point)) result.append(point);
		}
		return result;
	}

	// One native broad-phase call for a retained scenery owner. Preserve
	// exact input order, strict depth and Rect2 endpoint semantics.
	static Array scenery_candidate_batch(const PackedVector2Array &points,
			const Array &bounds, const PackedFloat64Array &depths, const PackedByteArray &visible) {
		Array result;
		const int64_t count = bounds.size();
		if (depths.size() != count || visible.size() != count) return result;
		result.resize(count);
		for (int64_t i=0; i<count; ++i) {
			PackedVector2Array local;
			if (visible[i]) local = scenery_candidates(points, Rect2(bounds[i]), depths[i]);
			result[i] = local;
		}
		return result;
	}

	// Static, axis-aligned default-sample descriptors only. Dynamic sprites
	// still receive the original ordered broad-phase candidates.
	static bool scenery_descriptor_hit(Vector2 point,double depth,Rect2 bounds,const Ref<Image> &image,Rect2i source){
		if(point.y>=depth || image.is_null())return false;
		const Vector2 offsets[]={{0,-12},{0,-22},{-9,-8},{9,-8}};
		for(const auto &offset:offsets){
			const Vector2 sample=point+offset;
			if(!bounds.has_point(sample))continue;
			const Vector2 uv=(sample-bounds.position)/bounds.size;
			const Vector2i pixel=source.position+Vector2i(uv*Vector2(source.size));
			if(double(image->get_pixelv(pixel).a)>0.55)return true;
		}
		return false;
	}
	static Array scenery_resolve_batch(const PackedVector2Array &points,const Array &bounds,
			const PackedFloat64Array &depths,const PackedByteArray &visible,const Array &descriptors,Vector2 player){
		Array result;
		const int64_t count=bounds.size();
		if(depths.size()!=count || visible.size()!=count || descriptors.size()!=count)return result;
		result.resize(count);
		for(int64_t i=0;i<count;++i){
			const Array d=descriptors[i];
			const Rect2 candidates=bounds[i];
			const double depth=depths[i];
			if(d.size()!=3){
				result[i]=visible[i]?scenery_candidates(points,candidates,depth):PackedVector2Array();
				continue;
			}
			bool occluded=false,force=false;
			if(visible[i]){
				const Rect2 box=d[0];
				const Ref<Image> image=d[1];
				const Rect2i source=d[2];
				for(int64_t j=0;j<points.size();++j){
					const Vector2 point=points[j];
					if(point.y<depth && candidates.has_point(point) && scenery_descriptor_hit(point,depth,box,image,source)){
						occluded=true;break;
					}
				}
				force=candidates.has_point(player) && scenery_descriptor_hit(player,depth,box,image,source);
			}
			result[i]=Vector2i(occluded,force);
		}
		return result;
	}

	// Only the arithmetic scans of the existing incremental route search.
	// GDScript owns query lifetime, visibility, budgets and exact tie order.
	static int route_minimum_index(const PackedFloat32Array& costs,const PackedFloat32Array& heuristic,const PackedByteArray& visited,int first,int end,double best){
		if(first<0||end<first||end>costs.size()||end>heuristic.size()||end>visited.size())return -1;
		const auto* c=costs.ptr();const auto* h=heuristic.ptr();const auto* v=visited.ptr();
		int result=-1;
		for(int i=first;i<end;++i){
			if(v[i])continue;
			const double priority=double(c[i])+double(h[i]);
			if(priority<best){best=priority;result=i;}
		}
		return result;
	}
	static PackedFloat64Array route_link_candidates(const PackedVector2Array& nodes,const PackedFloat32Array& costs,const PackedByteArray& visited,int current,int first,int end){
		PackedFloat64Array result;
		if(current<0||current>=nodes.size()||current>=costs.size()||first<0||end<first||end>nodes.size()||end>costs.size()||end>visited.size())return result;
		const auto* n=nodes.ptr();const auto* c=costs.ptr();const auto* v=visited.ptr();
		const Vector2 origin=n[current];const double base=c[current];
		result.resize((end-first)*2);
		auto* out=result.ptrw();int used=0;
		for(int i=first;i<end;++i){
			if(v[i])continue;
			const double cost=base+double(origin.distance_to(n[i]));
			if(cost>=double(c[i]))continue;
			out[used++]=i;out[used++]=cost;
		}
		result.resize(used);
		return result;
	}

	template<bool Count,bool Prepared=false>
	static bool footprint_sweep_impl(Vector2 from, Vector2 to, float radius, Rect2 sweep,
			const PackedInt32Array &keys, const Array &bounds, const Array &polygons, const Array &closed, int64_t *counts, const Array *prepared=nullptr) {
		for (int k = 0; k < keys.size(); ++k) {
			if constexpr(Count)++counts[0];
			const int i = keys[k];
			if (i < 0 || i >= bounds.size() || i >= polygons.size() || i >= closed.size()) return false;
			const Rect2 box = bounds[i];
			if (!sweep.intersects(box)) continue;
			if constexpr(Count)++counts[1];
			const PackedVector2Array polygon = polygons[i];
			if(box.has_point(from)){
				if constexpr(Count)++counts[2];
				if(Geometry2D::get_singleton()->is_point_in_polygon(from,polygon))return false;
			}
			if(box.has_point(to)){
				if constexpr(Count)++counts[2];
				if(Geometry2D::get_singleton()->is_point_in_polygon(to,polygon))return false;
			}
			const PackedVector2Array points = closed[i];
			PackedVector4Array edges;
			if constexpr(Prepared){
				if(i>=prepared->size())return false;
				edges=(*prepared)[i];
				if(edges.size()!=points.size()-1)return false;
			}
			for (int j = 1; j < points.size(); ++j){
				if constexpr(Count)++counts[3];
				if constexpr(Prepared){
					const Vector4 edge=edges[j-1];
					const float length=edge.z;
					const Vector2 axis(edge.x,edge.y);
					if constexpr(Count)++counts[4];
					const float contact=length<=0.0001f
						? circle_contact(from,to-from,points[j-1],radius)
						: wall_contact(from,to-from,{points[j-1],points[j],axis,axis.orthogonal(),length},radius);
					if(contact<infinity)return false;
				}else if(screen_contact(from,to,points[j-1],points[j],radius)<infinity)return false;
			}
		}
		return true;
	}
	static bool clear_footprint_sweep(Vector2 from, Vector2 to, float radius, Rect2 sweep,
			const PackedInt32Array &keys, const Array &bounds, const Array &polygons, const Array &closed) {
		return footprint_sweep_impl<false>(from,to,radius,sweep,keys,bounds,polygons,closed,nullptr);
	}
	static PackedInt64Array profile_footprint_sweep(Vector2 from, Vector2 to, float radius, Rect2 sweep,
			const PackedInt32Array &keys, const Array &bounds, const Array &polygons, const Array &closed) {
		int64_t counts[4]{};
		const bool clear=footprint_sweep_impl<true>(from,to,radius,sweep,keys,bounds,polygons,closed,counts);
		PackedInt64Array result;
		result.append(clear?1:0);
		for(auto count:counts)result.append(count);
		return result;
	}
	// Closed footprint data are immutable after registration by FormationCover.
	// Store the exact float length and axis from screen_contact; degenerate
	// edges still use the original circle kernel. No approximate filtering.
	static PackedVector4Array prepare_footprint_edges(const PackedVector2Array &closed){
		PackedVector4Array result;
		for(int j=1;j<closed.size();++j){
			const Vector2 a=closed[j-1],b=closed[j];
			const float length=a.distance_to(b);
			const Vector2 axis=length<=0.0001f?Vector2():(b-a)/length;
			result.append(Vector4(axis.x,axis.y,length,0));
		}
		return result;
	}
	static bool clear_prepared_footprint_sweep(Vector2 from,Vector2 to,float radius,Rect2 sweep,
			const PackedInt32Array &keys,const Array &bounds,const Array &polygons,const Array &closed,const Array &prepared){
		return footprint_sweep_impl<false,true>(from,to,radius,sweep,keys,bounds,polygons,closed,nullptr,&prepared);
	}
	static PackedInt64Array profile_prepared_footprint_sweep(Vector2 from,Vector2 to,float radius,Rect2 sweep,
			const PackedInt32Array &keys,const Array &bounds,const Array &polygons,const Array &closed,const Array &prepared){
		int64_t counts[5]{};
		const bool clear=footprint_sweep_impl<true,true>(from,to,radius,sweep,keys,bounds,polygons,closed,counts,&prepared);
		PackedInt64Array result;
		result.append(clear?1:0);
		for(auto count:counts)result.append(count);
		return result;
	}

	static PackedFloat64Array ward_contacts(const PackedVector4Array &rays, const PackedFloat64Array &times,
			const PackedVector2Array &points, double deploy, double expires, double now, Vector2 velocity, float radius) {
		PackedFloat64Array result;
		if(rays.size()*2!=times.size() || points.size()<2) return result;
		result.resize(rays.size());
		const double inf=std::numeric_limits<double>::infinity();
		Vector2 low=points[0], high=points[0];
		for(int i=1;i<points.size();++i) {
			const auto p=points[i]; low.x=std::min(low.x,p.x); low.y=std::min(low.y,p.y);
			high.x=std::max(high.x,p.x); high.y=std::max(high.y,p.y);
		}
		low-=Vector2(radius,radius); high+=Vector2(radius,radius);
		for(int i=0;i<rays.size();++i) {
			const auto ray=rays[i]; const double start=times[i*2], duration=times[i*2+1];
			double begin=std::max(start,deploy), end=std::min(start+duration,expires);
			double arrival=inf;
			if(begin<end && duration>0) {
				const Vector2 a(ray.x,ray.y),b(ray.z,ray.w);
				auto contact=[&](double lo,double hi)->double {
					const Vector2 from=a.lerp(b,(lo-start)/duration)-velocity*std::clamp(lo-now,0.0,0.5);
					const Vector2 to=a.lerp(b,(hi-start)/duration)-velocity*std::clamp(hi-now,0.0,0.5);
					if(std::max(from.x,to.x)<low.x || std::min(from.x,to.x)>high.x ||
					   std::max(from.y,to.y)<low.y || std::min(from.y,to.y)>high.y) return inf;
					const float f=polyline_contact(from,to,points,radius);
					return std::isfinite(f)?lo+(hi-lo)*f:inf;
				};
				const double split=now+0.5;
				if(velocity!=Vector2() && begin<split && split<end) {
					arrival=contact(begin,split); begin=split;
				}
				if(!std::isfinite(arrival)) arrival=contact(begin,end);
			}
			result.set(i,arrival);
		}
		return result;
	}

	// Packed candidate scoring. No Godot object access in the numerical loop.
	static PackedFloat64Array ward_score(const PackedVector4Array &rays,
			const PackedFloat64Array &times, const PackedVector4Array &data,
			const PackedInt32Array &victims, const PackedVector2Array &health,
			const PackedVector2Array &points, double deploy, double now, Vector2 velocity,
			float radius, double hp, double window, int lane, double outer) {
		PackedFloat64Array out;
		const int n=rays.size();
		if(data.size()!=n || victims.size()!=n || times.size()!=2*n) return out;
		const double inf=std::numeric_limits<double>::infinity();
		const auto arrivals=ward_contacts(rays,times,points,-inf,deploy+window,now,velocity,radius);
		if(arrivals.size()!=n) return out;
		std::vector<int> order;
		order.reserve(n);
		for(int i=0;i<n;++i) if(arrivals[i]<deploy+window) order.push_back(i);
		std::stable_sort(order.begin(),order.end(),[&](int a,int b){return arrivals[a]<arrivals[b];});
		// Equal contact times can affect finite HP consumption. Preserve the
		// original Godot sort and tie behavior by asking the caller to fall back.
		for(size_t i=1;i<order.size();++i)
			if(arrivals[order[i]]==arrivals[order[i-1]]) return out;
		std::vector<double> damage(health.size(),0.0);
		std::vector<int> touched;
		std::vector<unsigned char> seen(health.size(),0);
		double first=inf,lane_first=inf,risk=0;
		int lane_hits=0,outer_hits=0; bool late=false;
		for(int i:order) {
			const int v=victims[i]; const auto d=data[i];
			const bool same_lane=int(d.w)==lane;
			if(arrivals[i]<deploy) { late=late||(v>=0&&same_lane); continue; }
			if(v>=0 && v<health.size()) {
				first=std::min(first,arrivals[i]);
				if(!seen[v]) {seen[v]=1;touched.push_back(v);}
				damage[v]+=d.y;
				if(same_lane) {
					lane_first=std::min(lane_first,arrivals[i]); ++lane_hits;
					if(d.z<=outer) ++outer_hits;
				}
			}
			hp=std::round(hp)-std::max(0.0,std::round(double(d.x)));
			if(hp<=0.0001) break;
		}
		for(int v:touched) {
			const auto h=health[v];
			if(h.y>0) risk+=std::min(damage[v],double(h.x))*(2.0-double(h.x)/h.y);
		}
		if(risk>0) risk*=1.0+0.30*std::clamp(1.0-(first-deploy)/window,0.0,1.0);
		out.resize(6); out.set(0,risk); out.set(1,first); out.set(2,lane_first);
		out.set(3,lane_hits); out.set(4,outer_hits); out.set(5,late?1:0);
		return out;
	}

	// Coverage is resolved globally by time, preserving finite wall HP and
	// blocking each ray at most once. Equal-time contacts use legacy fallback.
	static PackedInt32Array ward_uncovered(const PackedVector4Array &rays,const PackedFloat64Array &times,
			const PackedFloat64Array &powers,const PackedVector2Array &points,const PackedInt32Array &offsets,
			const PackedFloat64Array &wall_times,const PackedVector2Array &motions,double now,float radius) {
		PackedInt32Array out;
		const int n=rays.size(),w=motions.size();
		if(times.size()!=2*n||powers.size()!=n||wall_times.size()!=3*w||offsets.size()!=w+1||
		   offsets[0]!=0||offsets[w]!=points.size())return out;
		struct Hit {double at;int ray,wall;};
		std::vector<Hit> hits;std::vector<double> hp(w);
		std::vector<unsigned char> blocked(n,0);
		for(int j=0;j<w;++j) {
			if(offsets[j]<0||offsets[j+1]<offsets[j]+2||offsets[j+1]>points.size())return out;
			PackedVector2Array curve;curve.resize(offsets[j+1]-offsets[j]);
			for(int k=offsets[j];k<offsets[j+1];++k)curve.set(k-offsets[j],points[k]);
			hp[j]=wall_times[j*3+2];
			const auto arrivals=ward_contacts(rays,times,curve,wall_times[j*3],wall_times[j*3+1],now,motions[j],radius);
			if(arrivals.size()!=n)return out;
			for(int i=0;i<n;++i)if(arrivals[i]<wall_times[j*3+1])hits.push_back({arrivals[i],i,j});
		}
		std::sort(hits.begin(),hits.end(),[](const Hit&a,const Hit&b){return a.at<b.at;});
		for(size_t i=1;i<hits.size();++i)if(hits[i].at==hits[i-1].at)return out;
		for(const auto &hit:hits) {
			if(blocked[hit.ray]||hp[hit.wall]<=0)continue;
			blocked[hit.ray]=1;
			hp[hit.wall]=std::max(0.0,std::round(hp[hit.wall])-std::max(0.0,std::round(powers[hit.ray])));
		}
		out.resize(n+1);out.set(0,1);
		for(int i=0;i<n;++i)out.set(i+1,blocked[i]);
		return out;
	}

	// Geometry and caster search share a single call per incoming lane.
	// Each option includes its source crossing, predicted center, caster
	// and nine points. Terrain and status side effects remain on main.
	static Dictionary ward_options(const PackedVector4Array &geometry,const PackedVector2Array &casters,
			double span,double depth,double reach,double lead) {
		Dictionary result; PackedVector2Array curves, centers, events;
		PackedInt32Array owners, choices, event_ends;
		if(geometry.size()%4!=0)return result;
		auto nearest=[&](Vector2 point) {
			double best=reach*reach;int choice=-1;
			for(int j=0;j<casters.size();++j){double d=point.distance_squared_to(casters[j]);if(d<best){best=d;choice=j;}}
			return choice;
		};
		for(int i=0;i<geometry.size()/4;++i) {
			const auto a=geometry[i*4],b=geometry[i*4+1],c=geometry[i*4+2],d=geometry[i*4+3];
			const Vector2 target(a.x,a.y),outward(a.z,a.w),base(b.x,b.y),motion(c.x,c.y);
			const Vector2 side=outward.orthogonal();
			const double gap=std::max(8.0,double(d.x)+10.0-depth);
			const Vector2 direct=target+outward*(42.0+depth);
			events.append(direct);
			const bool in_range=nearest(direct)>=0;
			const int count=in_range?2:5;
			for(int k=0;k<count;++k) {
				const Vector2 anchor=k==0?target:base;
				const double g=k==0?42.0:(in_range?gap:42.0+36.0*k);
				const Vector2 center=anchor+outward*(g+depth)+motion*lead;
				owners.append(i);centers.append(center);choices.append(nearest(center));
				event_ends.append(events.size());
				for(int q=0;q<9;++q){const double v=q/4.0-1.0;curves.append(anchor+side*(span*v)+outward*(g+depth*(1.0-v*v)));}
			}
		}
		result["curves"]=curves;result["centers"]=centers;result["owners"]=owners;
		result["casters"]=choices;result["events"]=events;result["event_ends"]=event_ends;
		return result;
	}

	// All candidates share the same immutable threat set. Only primitive
	// buffers are accessed by workers; no Variant/Object calls off main.
	static PackedFloat64Array ward_score_batch(const PackedVector4Array &rays,
			const PackedFloat64Array &times,const PackedVector4Array &data,
			const PackedInt32Array &victims,const PackedVector2Array &health,
			const PackedVector2Array &curves,const PackedVector2Array &motions,
			double deploy,double now,float radius,double hp,double window,int lane,double outer,int workers) {
		PackedFloat64Array out;
		const int n=rays.size(), count=motions.size(), h=health.size();
		if(data.size()!=n||victims.size()!=n||times.size()!=2*n||curves.size()!=count*9||window<=0) return out;
		out.resize(count*7);
		auto *dst=out.ptrw();
		const auto *r=rays.ptr(); const auto *ts=times.ptr(); const auto *d=data.ptr();
		const auto *vs=victims.ptr(); const auto *hs=health.ptr();
		const auto *cs=curves.ptr(); const auto *ms=motions.ptr();
		const double inf=std::numeric_limits<double>::infinity();
		auto compute=[&](int start,int end) {
			std::vector<std::pair<double,int>> hits;
			std::vector<double> damage(h);
			std::vector<int> touched;
			std::vector<unsigned char> seen(h);
			hits.reserve(n);touched.reserve(h);
			for(int k=start;k<end;++k) {
				const auto *points=cs+k*9;const auto velocity=ms[k];
				Vector2 low=points[0],high=points[0];
				for(int q=1;q<9;++q) {low.x=std::min(low.x,points[q].x);low.y=std::min(low.y,points[q].y);high.x=std::max(high.x,points[q].x);high.y=std::max(high.y,points[q].y);}
				low-=Vector2(radius,radius);high+=Vector2(radius,radius);
				hits.clear();
				for(int v:touched){damage[v]=0.0;seen[v]=0;}
				touched.clear();
				for(int j=0;j<n;++j) {
					const double begin=ts[j*2],duration=ts[j*2+1],finish=std::min(begin+duration,deploy+window);
					if(duration<=0||begin>=finish)continue;
					const Vector2 a(r[j].x,r[j].y),b(r[j].z,r[j].w);
					auto contact=[&](double lo,double hi) {
						const Vector2 from=a.lerp(b,(lo-begin)/duration)-velocity*std::clamp(lo-now,0.0,0.5);
						const Vector2 to=a.lerp(b,(hi-begin)/duration)-velocity*std::clamp(hi-now,0.0,0.5);
						if(std::max(from.x,to.x)<low.x||std::min(from.x,to.x)>high.x||std::max(from.y,to.y)<low.y||std::min(from.y,to.y)>high.y)return inf;
						float f=infinity;
						for(int q=1;q<9;++q)f=std::min(f,screen_contact(from,to,points[q-1],points[q],radius));
						return std::isfinite(f)?lo+(hi-lo)*f:inf;
					};
					double arrival=inf,lo=begin;
					if(velocity!=Vector2()&&lo<now+0.5&&now+0.5<finish){arrival=contact(lo,now+0.5);lo=now+0.5;}
					if(!std::isfinite(arrival))arrival=contact(lo,finish);
					if(arrival<deploy+window)hits.emplace_back(arrival,j);
				}
				std::sort(hits.begin(),hits.end());
				double *o=dst+k*7;
				o[0]=1;
				for(size_t j=1;j<hits.size();++j)if(hits[j].first==hits[j-1].first){o[0]=0;break;}
				if(o[0]==0){std::fill(o+1,o+7,0.0);continue;}
				double remaining=hp,first=inf,lane_first=inf,risk=0;int lane_hits=0,outer_hits=0;bool late=false;
				for(auto [arrival,j]:hits) {
					const int v=vs[j];const bool same=int(d[j].w)==lane;
					if(arrival<deploy){late=late||(v>=0&&same);continue;}
					if(v>=0&&v<h){first=std::min(first,arrival);if(!seen[v]){seen[v]=1;touched.push_back(v);}damage[v]+=d[j].y;
						if(same){lane_first=std::min(lane_first,arrival);++lane_hits;if(d[j].z<=outer)++outer_hits;}}
					remaining=std::round(remaining)-std::max(0.0,std::round(double(d[j].x)));
					if(remaining<=0.0001)break;
				}
				for(int v:touched)if(hs[v].y>0)risk+=std::min(damage[v],double(hs[v].x))*(2.0-double(hs[v].x)/hs[v].y);
				if(risk>0)risk*=1.0+0.30*std::clamp(1.0-(first-deploy)/window,0.0,1.0);
				o[1]=risk;o[2]=first;o[3]=lane_first;o[4]=lane_hits;o[5]=outer_hits;o[6]=late?1:0;
			}
		};
		ward_candidate_checks+=int64_t(n)*count;
		if(workers>1&&count>=2&&int64_t(n)*count>=64){++ward_parallel_batches;++ward_score_parallel;ArmyWorkers::instance().parallel(count,workers,compute);}
		else{++ward_serial_batches;++ward_score_serial;compute(0,count);}
		return out;
	}

	static float shield_contact(Vector2 from, Vector2 to, Vector2 center, Vector2 facing) {
		return ProjectileContact::shield(from, to, center, facing);
	}

	static float body_contact(Vector2 from, Vector2 to, Vector2 center, float radius) {
		return circle_contact(from, to - from, center, radius + bullet_radius);
	}

	static void reset_ward_counters() {ward_parallel_batches=ward_serial_batches=ward_candidate_checks=0;ward_victim_parallel=ward_victim_serial=ward_score_parallel=ward_score_serial=0;}
	static Dictionary ward_counters() {
		Dictionary result;result["parallel_batches"]=ward_parallel_batches;
		result["serial_batches"]=ward_serial_batches;result["candidate_checks"]=ward_candidate_checks;
		result["victim_parallel_batches"]=ward_victim_parallel;result["victim_serial_batches"]=ward_victim_serial;
		result["score_parallel_batches"]=ward_score_parallel;result["score_serial_batches"]=ward_score_serial;return result;
	}

	// One call per warning, not one call per candidate defender.
	// Candidate order is inherited from the existing broad phase, including ties.
	static PackedFloat64Array ward_victims(const PackedVector4Array &rays,
			const PackedVector2Array &timing, const PackedVector2Array &positions,
			const PackedVector2Array &motions, const PackedVector4Array &shape,
			const PackedInt32Array &candidates, const PackedInt32Array &offsets,
			double facing_dot, double shield_reduction, int workers) {
		const int count = positions.size(), nr = rays.size();
		PackedFloat64Array out;
		if (motions.size()!=count || shape.size()!=count || timing.size()!=nr ||
				offsets.size()!=nr+1 || offsets[0]!=0 || offsets[nr]!=candidates.size()) return out;
		for(int j=0;j<nr;++j) if(offsets[j]<0 || offsets[j]>offsets[j+1] || offsets[j+1]>candidates.size()) return out;
		out.resize(nr*3);
		auto *dst=out.ptrw();
		const auto *ray_data=rays.ptr(); const auto *time_data=timing.ptr();
		const auto *pos_data=positions.ptr(); const auto *motion_data=motions.ptr();
		const auto *shape_data=shape.ptr(); const auto *candidate_data=candidates.ptr();
		const auto *offset_data=offsets.ptr();
		auto compute=[&](int begin,int end) {
		for (int j=begin;j<end;++j) {
			const auto ray=ray_data[j];
			const Vector2 from(ray.x,ray.y), to(ray.z,ray.w);
			const double delay=time_data[j].x, duration=time_data[j].y;
			const auto incoming=(from-to).normalized();
			double best=infinity, reduction=1.0;
			int victim=-1;
			for (int k=offset_data[j];k<offset_data[j+1];++k) {
				const int index=candidate_data[k];
				if (index<0 || index>=count) continue;
				const auto center=pos_data[index], motion=motion_data[index];
				const auto sh=shape_data[index];
				const Vector2 facing(sh.y,sh.z);
				const float radius=sh.x;
				auto contact=[&](Vector2 a,Vector2 b,Vector2 c)->double {
					const float margin=std::max(32.0f,radius);
					if(c.x<std::min(a.x,b.x)-margin || c.x>std::max(a.x,b.x)+margin ||
					   c.y<std::min(a.y,b.y)-margin || c.y>std::max(a.y,b.y)+margin) return infinity;
					float hit=body_contact(a,b,c,radius);
					if(facing!=Vector2()) hit=std::min(hit,shield_contact(a,b,c,facing));
					return hit;
				};
				double hit=infinity;
				if (motion.length_squared()>1.0f && duration>0) {
					const double lead=std::min(delay,0.5);
					Vector2 c=center+motion*lead;
					const double moving=std::min(duration,0.5-lead), fraction=moving/duration;
					const Vector2 split=from.lerp(to,fraction);
					if(moving>0) {
						const auto displacement=motion*moving;
						const double h=contact(from,split-displacement,c);
						if(std::isfinite(h)) hit=h*fraction;
						c+=displacement;
					}
					if(!std::isfinite(hit) && fraction<1) {
						const double h=contact(split,to,c);
						if(std::isfinite(h)) hit=fraction+(1-fraction)*h;
					}
				} else hit=contact(from,to,center);
				if(hit<best) {
					best=hit; victim=index;
					reduction=facing!=Vector2() && incoming.dot(facing)>facing_dot ? 1.0-shield_reduction:1.0;
				}
			}
			dst[j*3]=victim; dst[j*3+1]=best; dst[j*3+2]=reduction;
		}
		};
		ward_candidate_checks+=candidates.size();
		if(workers>1 && nr>=4 && candidates.size()>=128) {
			++ward_parallel_batches;++ward_victim_parallel;
			ArmyWorkers::instance().parallel(nr,workers,compute);
		} else {++ward_serial_batches;++ward_victim_serial;compute(0,nr);}
		return out;
	}

	// Reset explicitly at measurement boundary; clear() retains profiling mode.
	// Diagnostic switch only. A mode transition must discard the previous
	// grid regardless of which bookkeeping policy built it.
	void set_sparse_grid(bool enabled){use_sparse_grid=enabled;}
	void set_row_span(bool enabled){use_row_span=enabled;}
	void set_inserted_row_span(bool enabled){reuse_inserted_row_span=enabled;}
	void set_shield_direction_reuse(bool enabled){reuse_shield_direction=enabled;shield_direction_builds=shield_direction_hits=0;}
	Dictionary shield_direction_statistics()const{Dictionary d;d["builds"]=int64_t(shield_direction_builds);d["hits"]=int64_t(shield_direction_hits);return d;}
	void set_body_bounds(bool enabled){use_body_bounds=enabled;}
	bool body_bounds_enabled()const{return use_body_bounds;}
	Dictionary body_bounds_statistics()const{
		Dictionary d;d["builds"]=int64_t(body_bounds_builds);d["queries"]=int64_t(body_bounds_queries);d["rejected"]=int64_t(body_bounds_rejected);return d;
	}
	void set_collision_probe(const Ref<BulletSimulation>& peer,bool reverse){
		collision_probe.unref();
		collision_probe_ticks=collision_probe_mismatches=0;collision_probe_reverse=reverse;
		if(peer.is_valid()&&peer.ptr()!=this&&peer->collision_probe.is_null()){
			// Mirror the previous grid as well as its bookkeeping so the
			// first measured tick starts with the same clear workload.
			peer->grid=grid;std::copy_n(touched_cells.begin(),touched_count,peer->touched_cells.begin());
			peer->touched_count=touched_count;peer->occupied_rows=occupied_rows;
			peer->eligible_walls=eligible_walls;
			collision_probe=peer;
		}
	}
	Dictionary collision_probe_statistics()const{
		Dictionary d;d["ticks"]=int64_t(collision_probe_ticks);d["mismatches"]=int64_t(collision_probe_mismatches);return d;
	}
	// Compare simulation fields explicitly; padding is not part of state.
	bool same_collision_state(const BulletSimulation& peer)const{
		if(bullets.size()!=peer.bullets.size()||impact_count!=peer.impact_count||army_participation!=peer.army_participation||largest_player_hit!=peer.largest_player_hit||
			!(player_damage==peer.player_damage)||!(arcane_direct_damage==peer.arcane_direct_damage)||!(shell_hits==peer.shell_hits)||!(shell_profiles==peer.shell_profiles)||
			!(chain_hits==peer.chain_hits)||!(chain_velocities==peer.chain_velocities)||!(chain_trails==peer.chain_trails)||!(chain_arrivals==peer.chain_arrivals))return false;
		for(size_t i=0;i<impact_count;++i){
			const auto& a=impacts[i];const auto& b=peer.impacts[i];
			if(a.point!=b.point||a.axis!=b.axis||a.kind!=b.kind||a.target!=b.target)return false;
		}
		for(size_t i=0;i<bullets.size();++i){
			const auto& a=bullets[i];const auto& b=peer.bullets[i];
			if(a.position!=b.position||a.previous!=b.previous||a.velocity!=b.velocity||a.life!=b.life||a.damage!=b.damage||a.team!=b.team||a.serial!=b.serial||
				a.kind!=b.kind||a.guidance_target!=b.guidance_target||a.retarget_available!=b.retarget_available||a.excluded_body!=b.excluded_body||
				a.player_owned!=b.player_owned||a.range_circle!=b.range_circle||a.army_contribution!=b.army_contribution||a.target!=b.target||
				a.hit_fraction!=b.hit_fraction||a.blocked!=b.blocked)return false;
		}
		return true;
	}
	void set_wall_rows(bool enabled){use_wall_rows=enabled;}
	void set_shield_term_reuse(bool enabled){reuse_shield_terms=enabled;}
	void set_shield_bounds(bool enabled){use_shield_bounds=enabled;}
	bool shield_bounds_enabled()const{return use_shield_bounds;}
	Dictionary shield_bounds_statistics()const{
		Dictionary d;d["player_queries"]=int64_t(shield_bounds_queries[0]);d["player_rejected"]=int64_t(shield_bounds_rejects[0]);
		d["boss_queries"]=int64_t(shield_bounds_queries[1]);d["boss_rejected"]=int64_t(shield_bounds_rejects[1]);return d;
	}
	int64_t shield_term_reuse_count()const{return int64_t(shield_term_reuses);}
	Dictionary wall_row_statistics()const{
		Dictionary d;
		d["build_entries"]=int64_t(wall_row_build_writes);d["queries"]=int64_t(wall_row_queries);
		d["rejected"]=int64_t(wall_row_rejected);d["skipped_walls"]=int64_t(wall_row_skipped);return d;
	}
	Dictionary row_span_statistics() const {
		Dictionary d;
		d["prepass_reads"]=int64_t(span_prepass_reads);
		d["queries"]=int64_t(span_queries);
		d["skipped_rows"]=int64_t(span_skipped_rows);
		return d;
	}
	void set_touched_grid(bool enabled){
		if(use_touched_grid==enabled)return;
		for(auto &cell:grid)cell.clear();
		touched_count=0;
		use_touched_grid=enabled;
	}
	void set_wall_filtering(bool enabled){use_wall_filtering=enabled;}
	void set_work_profiling(bool enabled){work_profiling=enabled;projectile_work={};buffer_work={};buffer_calls=buffer_live_rows=buffer_capacity_rows=buffer_bytes=0;buffer_resize_calls=buffer_storage_reuses=buffer_cow_relocations=buffer_tail_rows_written=0;}
	Dictionary work_statistics()const{
		Dictionary d;
		auto put=[&](const char* prefix,const ThreadWork::Totals& t){
			String p(prefix);d[p+"_samples"]=int64_t(t.samples);d[p+"_cpu_samples"]=int64_t(t.cpu_samples);d[p+"_cycle_samples"]=int64_t(t.cycle_samples);d[p+"_cpu_ns"]=int64_t(t.cpu_ns);d[p+"_cycles"]=int64_t(t.cycles);
		};
		put("projectile",projectile_work);put("buffer",buffer_work);
		d["buffer_calls"]=int64_t(buffer_calls);d["buffer_live_rows"]=int64_t(buffer_live_rows);d["buffer_capacity_rows"]=int64_t(buffer_capacity_rows);d["buffer_bytes"]=int64_t(buffer_bytes);
		d["buffer_resize_calls"]=int64_t(buffer_resize_calls);d["buffer_storage_reuses"]=int64_t(buffer_storage_reuses);
		d["buffer_cow_relocations"]=int64_t(buffer_cow_relocations);d["buffer_tail_rows_written"]=int64_t(buffer_tail_rows_written);return d;
	}
	void set_operation_counting(bool enabled){count_operations=enabled;operation_counts={};span_prepass_reads=span_queries=span_skipped_rows=0;wall_row_build_writes=wall_row_queries=wall_row_rejected=wall_row_skipped=0;shield_term_reuses=0;body_bounds_builds=body_bounds_queries=body_bounds_rejected=0;shield_bounds_queries[0]=shield_bounds_queries[1]=shield_bounds_rejects[0]=shield_bounds_rejects[1]=0;}
	Dictionary operation_statistics() const {
		Dictionary d;
		d["ticks"]=operation_counts.ticks;
		d["bullet_visits"]=operation_counts.bullet_visits;
		d["grid_clears"]=operation_counts.grid_clears;
		d["grid_inserts"]=operation_counts.grid_inserts;
		d["grid_touch_checks"]=operation_counts.grid_touch_checks;
		d["grid_touch_records"]=operation_counts.grid_touch_records;
		d["grid_cell_visits"]=operation_counts.grid_cell_visits;
		d["grid_mask_resets"]=operation_counts.grid_mask_resets;
		d["grid_mask_writes"]=operation_counts.grid_mask_writes;
		d["grid_row_queries"]=operation_counts.grid_row_queries;
		d["body_candidates"]=operation_counts.body_candidates;
		d["body_bounds_passes"]=operation_counts.body_bounds_passes;
		d["body_tests"]=operation_counts.body_tests;
		d["directional_shield_tests"]=operation_counts.directional_shield_tests;
		d["wall_candidates"]=operation_counts.wall_candidates;
		d["wall_filter_checks"]=operation_counts.wall_filter_checks;
		d["wall_filter_entries"]=operation_counts.wall_filter_entries;
		d["wall_filter_builds"]=operation_counts.wall_filter_builds;
		d["wall_list_queries"]=operation_counts.wall_list_queries;
		d["wall_bounds_passes"]=operation_counts.wall_bounds_passes;
		d["wall_segment_tests"]=operation_counts.wall_segment_tests;
		d["boss_shield_candidates"]=operation_counts.boss_shield_candidates;
		d["boss_shield_circle_tests"]=operation_counts.boss_shield_circle_tests;
		d["player_shield_candidates"]=operation_counts.player_shield_candidates;
		d["player_shield_circle_tests"]=operation_counts.player_shield_circle_tests;
		d["contacts_queued"]=operation_counts.contacts_queued;
		d["contact_sort_comparisons"]=operation_counts.contact_sort_comparisons;
		d["contact_resolutions"]=operation_counts.contact_resolutions;
		d["removal_visits"]=operation_counts.removal_visits;
		d["removed"]=operation_counts.removed;
		return d;
	}

	PackedFloat32Array advance(float delta, const PackedVector2Array &bodies, const PackedVector4Array &endpoints,
			const PackedVector4Array &wall_data, float wall_half_width, Rect2 bounds, const PackedVector4Array &units, bool collect_impacts, const PackedFloat32Array &body_radii,
			const PackedVector4Array &moving_shield, const Dictionary &guidance, const Dictionary &retargets, const PackedInt64Array &body_ids, const PackedInt32Array &defensive_contributions, float player_dash_time, const PackedVector4Array &boss_shield) {
		if(collision_probe.is_valid()){
			auto& peer=*collision_probe.ptr();
			// Copy only pre-tick bullet state, not a running scene. Both
			// scratch grids persist, and both receive identical inputs.
			peer.bullets=bullets;peer.next_serial=next_serial;peer.arrow_field=arrow_field;
			PackedFloat32Array actual,reference;
			if((collision_probe_ticks+int(collision_probe_reverse))%2==0){
				actual=advance_timed(delta,bodies,endpoints,wall_data,wall_half_width,bounds,units,collect_impacts,body_radii,moving_shield,guidance,retargets,body_ids,defensive_contributions,player_dash_time,boss_shield);
				reference=peer.advance_timed(delta,bodies,endpoints,wall_data,wall_half_width,bounds,units,collect_impacts,body_radii,moving_shield,guidance,retargets,body_ids,defensive_contributions,player_dash_time,boss_shield);
			}else{
				reference=peer.advance_timed(delta,bodies,endpoints,wall_data,wall_half_width,bounds,units,collect_impacts,body_radii,moving_shield,guidance,retargets,body_ids,defensive_contributions,player_dash_time,boss_shield);
				actual=advance_timed(delta,bodies,endpoints,wall_data,wall_half_width,bounds,units,collect_impacts,body_radii,moving_shield,guidance,retargets,body_ids,defensive_contributions,player_dash_time,boss_shield);
			}
			++collision_probe_ticks;
			if(!(actual==reference)||!same_collision_state(peer))++collision_probe_mismatches;
			return actual;
		}
		return advance_timed(delta,bodies,endpoints,wall_data,wall_half_width,bounds,units,collect_impacts,body_radii,moving_shield,guidance,retargets,body_ids,defensive_contributions,player_dash_time,boss_shield);
	}
	PackedFloat32Array advance_timed(float delta, const PackedVector2Array &bodies, const PackedVector4Array &endpoints,
			const PackedVector4Array &wall_data, float wall_half_width, Rect2 bounds, const PackedVector4Array &units, bool collect_impacts, const PackedFloat32Array &body_radii,
			const PackedVector4Array &moving_shield, const Dictionary &guidance, const Dictionary &retargets, const PackedInt64Array &body_ids, const PackedInt32Array &defensive_contributions, float player_dash_time, const PackedVector4Array &boss_shield) {
		ThreadWork::Scope scope(work_profiling?&projectile_work:nullptr);
		if(count_operations)return advance_impl<true>(delta,bodies,endpoints,wall_data,wall_half_width,bounds,units,collect_impacts,body_radii,moving_shield,guidance,retargets,body_ids,defensive_contributions,player_dash_time,boss_shield);
		return advance_impl<false>(delta,bodies,endpoints,wall_data,wall_half_width,bounds,units,collect_impacts,body_radii,moving_shield,guidance,retargets,body_ids,defensive_contributions,player_dash_time,boss_shield);
	}

	template<bool Count>
	PackedFloat32Array advance_impl(float delta, const PackedVector2Array &bodies, const PackedVector4Array &endpoints,
			const PackedVector4Array &wall_data, float wall_half_width, Rect2 bounds, const PackedVector4Array &units, bool collect_impacts, const PackedFloat32Array &body_radii,
			const PackedVector4Array &moving_shield, const Dictionary &guidance, const Dictionary &retargets, const PackedInt64Array &body_ids, const PackedInt32Array &defensive_contributions, float player_dash_time, const PackedVector4Array &boss_shield) {
		if constexpr(Count)++operation_counts.ticks;
		army_participation = 0;
		largest_player_hit = 0.0f;
		walls.clear();
		segments.clear();
		contacts.clear();
		impact_count = 0;
		chain_hits.clear();
		chain_velocities.clear();
		chain_trails.clear();
		chain_arrivals.clear();
		player_damage.clear();
		arcane_direct_damage.clear();
		shell_hits.clear();
		shell_profiles.clear();
		for (int i = 0; i < endpoints.size(); ++i) {
			const Vector4 edge = endpoints[i];
			const Vector2 start(edge.x, edge.y);
			const Vector2 end(edge.z, edge.w);
			const float length = start.distance_to(end);
			const Vector2 axis = (end - start) / length;
			segments.push_back({start, end, axis, axis.orthogonal(), length});
		}
		for (int i = 0; i < wall_data.size(); ++i) {
			const Vector4 data = wall_data[i];
			const int first = static_cast<int>(data.z);
			const int end = static_cast<int>(data.w);
			Vector2 low = segments[first].start;
			Vector2 high = low;
			for (int j = first; j < end; ++j) {
				low = low.min(segments[j].end);
				high = high.max(segments[j].end);
			}
			walls.push_back({low, high, first, end, data.y, 0.0f, static_cast<int>(data.x)});
		}
		const bool has_shield = moving_shield.size() == 2;
		const Vector4 sweep = has_shield ? moving_shield[0] : Vector4();
		const Vector4 shield = has_shield ? moving_shield[1] : Vector4();
		const Vector2 shield_start(sweep.x, sweep.y);
		const Vector2 shield_end(sweep.z, sweep.w);
		const Vector2 shield_motion = shield_end - shield_start;
		const float shield_radius = shield.x + bullet_radius;
		float shield_mana = shield.y;
		const int shield_index = static_cast<int>(walls.size());
		const bool has_boss_shield = boss_shield.size() == 2;
		const Vector4 boss_sweep = has_boss_shield ? boss_shield[0] : Vector4();
		const Vector4 boss_config = has_boss_shield ? boss_shield[1] : Vector4();
		const Vector2 boss_start(boss_sweep.x, boss_sweep.y);
		const Vector2 boss_motion = Vector2(boss_sweep.z, boss_sweep.w) - boss_start;
		const float boss_radius = boss_config.x + bullet_radius;
		float boss_mana = boss_config.y;
		const int boss_shield_index = shield_index + 1;
		const bool shield_bounds=use_shield_bounds&&bullets.size()>=128;
		const ShieldSweepBounds player_envelope(shield_bounds&&has_shield,shield_start,shield_end,shield_radius,delta);
		const ShieldSweepBounds boss_envelope(shield_bounds&&has_boss_shield,boss_start,Vector2(boss_sweep.z,boss_sweep.w),boss_radius,delta);
		const float player_radius_squared=shield_radius*shield_radius,boss_radius_squared=boss_radius*boss_radius;
		const auto *body_positions = bodies.ptr();
		const auto *shield_contributions = defensive_contributions.size() == bodies.size() ? defensive_contributions.ptr() : nullptr;
		const auto *body_keys = body_ids.size() == bodies.size() ? body_ids.ptr() : nullptr;
		const bool mixed_teams = !units.is_empty();
		const auto *unit_data = units.ptr();
		const auto *radii = body_radii.size() == bodies.size() && !body_radii.is_empty() ? body_radii.ptr() : nullptr;
		const auto radius_for = [&](int body) {
			return radii == nullptr ? default_body_radius : radii[body];
		};
		float reach = 32.0f; // Also covers the directional shield's projected segment.
		if (radii != nullptr) {
			for (int i = 0; i < bodies.size(); ++i) {
				reach = std::max(reach, radii[i] + bullet_radius);
			}
		}
		// Derive the occupied y extent from the existing exact row masks.
		// Clipping cannot remove an occupied cell and never changes traversal
		// order. Count the preprocessing row-mask reads as query work too.
		const bool clip_rows=use_sparse_grid&&use_row_span&&bullets.size()>=128;
		int first_row[2]={rows,rows},last_row[2]={-1,-1};
		// Exact union of body centres. Reject only when the original
		// expanded swept rectangle cannot contain ANY eligible centre.
		// Preserve the original grid and narrow-phase ordering otherwise.
		const bool bound_teams=use_body_bounds&&clip_rows&&(bodies.size()>2||mixed_teams);
		Vector2 team_low[2]={Vector2(infinity,infinity),Vector2(infinity,infinity)};
		Vector2 team_high[2]={Vector2(-infinity,-infinity),Vector2(-infinity,-infinity)};
		bool team_finite[2]={true,true};
		if (bodies.size() > 2 || mixed_teams) {
			if(use_touched_grid){
				if constexpr(Count)operation_counts.grid_clears+=touched_count;
				for(size_t i=0;i<touched_count;++i)grid[touched_cells[i]].clear();
				touched_count=0;
			}else{
				if constexpr(Count)operation_counts.grid_clears+=grid.size();
				for(auto &cell:grid)cell.clear();
			}
			if(use_sparse_grid){
				occupied_rows.fill(0);
				if constexpr(Count)operation_counts.grid_mask_resets+=occupied_rows.size();
			}
			for (int i = mixed_teams ? 0 : 1; i < bodies.size(); ++i) {
				if constexpr(Count)++operation_counts.grid_inserts;
				const Vector2 position = body_positions[i];
				const int team = mixed_teams ? static_cast<int>(unit_data[i].x) : 1;
				if(bound_teams){
					if constexpr(Count)++body_bounds_builds;
					if(position.is_finite()){
						team_low[team]=team_low[team].min(position);
						team_high[team]=team_high[team].max(position);
					}else team_finite[team]=false;
				}
				const int x=cell_x(position.x),y=cell_y(position.y);
				const int index=team*columns*rows+y*columns+x;
				auto &cell=grid[index];
				if(use_touched_grid){
					if constexpr(Count)++operation_counts.grid_touch_checks;
					if(cell.empty()){
						touched_cells[touched_count++]=index;
						if constexpr(Count)++operation_counts.grid_touch_records;
					}
				}
				if(use_sparse_grid && cell.empty()){
					if(clip_rows&&reuse_inserted_row_span&&occupied_rows[team*rows+y]==0){
                        first_row[team]=std::min(first_row[team],y);
                        last_row[team]=std::max(last_row[team],y);
                    }
                    occupied_rows[team*rows+y]|=uint64_t(1)<<x;
					if constexpr(Count)++operation_counts.grid_mask_writes;
				}
				cell.push_back(i);
			}
		}
		if(clip_rows&&!reuse_inserted_row_span&&(bodies.size()>2||mixed_teams)&&!bullets.empty()){
			for(int team=0;team<2;++team){
				const int offset=team*rows;
				for(int y=0;y<rows;++y){
					if constexpr(Count){++operation_counts.grid_row_queries;++span_prepass_reads;}
					if(occupied_rows[offset+y]){first_row[team]=y;break;}
				}
				if(first_row[team]==rows)continue;
				for(int y=rows-1;y>first_row[team];--y){
					if constexpr(Count){++operation_counts.grid_row_queries;++span_prepass_reads;}
					if(occupied_rows[offset+y]){last_row[team]=y;break;}
				}
				if(last_row[team]<0)last_row[team]=first_row[team];
			}
		}
		// Build only categories encountered in this tick. Retain vector capacity,
		// never indices across ticks (walls can move, reorder, appear or expire).
		// Tiny workloads use the original scan to avoid setup overhead.
		const bool filter_walls=use_wall_filtering && bullets.size()>4 && !walls.empty();
		// One 64-bit mask per y row and category; each bit is an original
		// eligible-list slot. OR the swept rows, then visit in original order.
		const bool wall_rows_enabled=use_wall_rows&&filter_walls&&bullets.size()>=128&&walls.size()>=4
			&&std::isfinite(wall_half_width)&&wall_half_width+bullet_radius>=0;
		const float wall_width=wall_half_width+bullet_radius;
		std::array<std::array<uint64_t,rows>,4> wall_row_masks;
		std::array<bool,4> wall_rows_ready{};
		std::array<bool,4> wall_list_ready{};
		for (int i = 0; i < get_count(); ++i) {
			if constexpr(Count)++operation_counts.bullet_visits;
			Bullet &bullet = bullets[i];
			bullet.previous = bullet.position;
			if (bullet.guidance_target != 0) {
				Variant aim = guidance.get(bullet.guidance_target, Variant());
				if (aim.get_type() != Variant::VECTOR2) {
					if (bullet.kind == arcane_chain_bolt || (bullet.kind >= arcane_shell_relay && is_arcane_shell(bullet.kind))) {
						bullet.target = -1;
						bullet.life = 0.0f;
						continue;
					}
					bullet.guidance_target = 0;
					if (bullet.retarget_available) {
						bullet.retarget_available = false;
						const Variant replacement = retargets.get(bullet.serial, Variant());
						if (replacement.get_type() == Variant::ARRAY) {
							const Array next = replacement;
							bullet.guidance_target = static_cast<int64_t>(next[0]);
							if (bullet.range_circle.z <= 0.0 && !is_arcane_shell(bullet.kind)) {
								bullet.life = std::max(bullet.life, static_cast<float>(next[1]));
							}
							aim = guidance.get(bullet.guidance_target, Variant());
						}
					}
				}
				if (aim.get_type() == Variant::VECTOR2) {
					const Vector2 offset = static_cast<Vector2>(aim) - bullet.position;
					const float limit = guided_turn_speed * std::min(delta, bullet.life);
					const float turn = std::clamp(static_cast<float>(bullet.velocity.angle_to(offset)), -limit, limit);
					bullet.velocity = bullet.velocity.rotated(turn);
				}
			}
			const float available_time = std::min(delta, bullet.life);
			const float duration = range_limited_duration(bullet, available_time);
			if (duration < available_time) {
				bullet.life = 0.0f;
			}
			const Vector2 travel = bullet.velocity * duration;
			bullet.position += travel;
			bullet.life -= delta;
			bullet.target = -1;
			bullet.blocked = false;
			const Vector2 sweep_low=bullet.previous.min(bullet.position);
			const Vector2 sweep_high=bullet.previous.max(bullet.position);
			const Vector2 low = sweep_low - Vector2(reach, reach);
			const Vector2 high = sweep_high + Vector2(reach, reach);
			float body_time = infinity;
			bool incoming_valid=false;Vector2 incoming;
			const auto try_body = [&](int target) {
				if constexpr(Count)++operation_counts.body_candidates;
				if (bullet.excluded_body != 0 && body_keys != nullptr && body_keys[target] == bullet.excluded_body) {
					return;
				}
				const Vector2 center = body_positions[target];
				if (center.x < low.x || center.x > high.x || center.y < low.y || center.y > high.y) {
					return;
				}
				if constexpr(Count)++operation_counts.body_bounds_passes;
				float hit = infinity;
				// Only the player body is intangible. Allied bodies, terrain and shields still resolve normally.
				if (target == 0 && bullet.team == 1 && player_dash_time > 0.0f) {
					if (player_dash_time >= duration) return;
					const float fraction = player_dash_time / duration;
					const Vector2 after_dash = bullet.previous.lerp(bullet.position, fraction);
					if constexpr(Count)++operation_counts.body_tests;
					const float tail_hit = body_contact(after_dash, bullet.position, center, radius_for(target));
					if (tail_hit < infinity) hit = fraction + tail_hit * (1.0f - fraction);
				} else {
					if constexpr(Count)++operation_counts.body_tests;
					hit = body_contact(bullet.previous, bullet.position, center, radius_for(target));
				}
				if (mixed_teams && unit_data[target].w > 0.0f) {
					if constexpr(Count)++operation_counts.directional_shield_tests;
					const Vector2 facing(unit_data[target].y, unit_data[target].z);
					if(reuse_shield_direction){
						if(!incoming_valid){incoming=(bullet.previous-bullet.position).normalized();incoming_valid=true;if constexpr(Count)++shield_direction_builds;}
						else if constexpr(Count)++shield_direction_hits;
						hit=std::min(hit,ProjectileContact::shield_with_direction(bullet.previous,bullet.position,center,facing,incoming));
					}else hit = std::min(hit, shield_contact(bullet.previous, bullet.position, center, facing));
				}

				// Ordinary boss shots use the same first-body contact as other shots.
				// Terrain bypass is independent of unit collision.
				if (hit < body_time) {
					body_time = hit;
					bullet.target = target;
					bullet.hit_fraction = hit;
				}
			};
			if (!mixed_teams && (bullet.team == 1 || bodies.size() == 2)) {
				try_body(1 - bullet.team);
			} else {
				const int team=1-bullet.team;
				bool skip_grid=false;
				if(bound_teams&&team_finite[team]){
					if constexpr(Count)++body_bounds_queries;
					skip_grid=high.x<team_low[team].x||low.x>team_high[team].x||
						high.y<team_low[team].y||low.y>team_high[team].y;
					if constexpr(Count)if(skip_grid)++body_bounds_rejected;
				}
				if(!skip_grid){
					const int x_min = cell_x(low.x);
					const int x_max = cell_x(high.x);
					int y_min=cell_y(low.y),y_max=cell_y(high.y);
					const int team_offset=team*columns*rows;
					if(clip_rows){
						const int original=y_max-y_min+1;
						y_min=std::max(y_min,first_row[team]);
						y_max=std::min(y_max,last_row[team]);
						if constexpr(Count){
							++span_queries;
							span_skipped_rows+=original-std::max(0,y_max-y_min+1);
						}
					}
					if(use_sparse_grid && x_max>x_min){
						// Range inclusive, no shift by 64 (columns<64).
						const uint64_t range=((uint64_t(1)<<(x_max+1))-1) & ~((uint64_t(1)<<x_min)-1);
						const int row_offset=(1-bullet.team)*rows;
						for(int y=y_min;y<=y_max;++y){
							if constexpr(Count)++operation_counts.grid_row_queries;
							uint64_t bits=occupied_rows[row_offset+y]&range;
							while(bits){
								const int x=first_set_column(bits);
								bits&=bits-1;
								if constexpr(Count)++operation_counts.grid_cell_visits;
								for(int candidate:grid[team_offset+y*columns+x])try_body(candidate);
							}
						}
					}else{
						for (int y = y_min; y <= y_max; ++y) {
							for (int x = x_min; x <= x_max; ++x) {
								if constexpr(Count)++operation_counts.grid_cell_visits;
								for (const int candidate : grid[team_offset + y * columns + x]) {
									try_body(candidate);
								}
							}
						}
					}
				}
			}
			const auto visit_wall = [&](int wall_index) {
				const Wall &wall=walls[wall_index];
				const float width = wall_half_width + bullet_radius;
				if (sweep_high.x < wall.low.x - width || sweep_low.x > wall.high.x + width ||
						sweep_high.y < wall.low.y - width || sweep_low.y > wall.high.y + width) {
					return;
				}
				float hit = infinity;
				if constexpr(Count)++operation_counts.wall_bounds_passes;
				int segment = wall.first;
				for (int j = wall.first; j < wall.end; ++j) {
					if constexpr(Count)++operation_counts.wall_segment_tests;
					const float candidate = wall_contact(bullet.previous, travel, segments[j], width);
					if (candidate < hit) {
						hit = candidate;
						segment = j;
					}
				}
				if (hit < infinity && hit <= body_time + 1e-6f) {
					contacts.push_back({hit * duration, i, wall_index, segment});
				}
			};
			const int category=filter_walls?wall_category(bullet):-1;
			if(category>=0){
				if constexpr(Count)++operation_counts.wall_list_queries;
				auto &list=eligible_walls[category];
				if(!wall_list_ready[category]){
					wall_list_ready[category]=true;
					list.clear();
					if constexpr(Count)++operation_counts.wall_filter_builds;
					for(int w=0;w<static_cast<int>(walls.size());++w){
						if constexpr(Count)++operation_counts.wall_filter_checks;
						if(wall_eligible(bullet,walls[w])){
							list.push_back(w);
							if constexpr(Count)++operation_counts.wall_filter_entries;
						}
					}
					if(wall_rows_enabled&&list.size()>=4&&list.size()<=64&&std::all_of(list.begin(),list.end(),[&](int w){if constexpr(Count)++wall_row_build_writes;return walls[w].low.is_finite()&&walls[w].high.is_finite();})){
						auto& masks=wall_row_masks[category];
						masks.fill(0);
						if constexpr(Count)wall_row_build_writes+=rows;
						for(size_t slot=0;slot<list.size();++slot){
							const auto& w=walls[list[slot]];
							const int first=wall_row(w.low.y-wall_width),last=wall_row(w.high.y+wall_width);
							for(int row=first;row<=last;++row){
								masks[row]|=uint64_t(1)<<slot;
								if constexpr(Count)++wall_row_build_writes;
							}
						}
						wall_rows_ready[category]=true;
					}
				}
				if(wall_rows_ready[category]&&sweep_low.is_finite()&&sweep_high.is_finite()){
					uint64_t bits=0;
					const int first=wall_row(sweep_low.y),last=wall_row(sweep_high.y);
					for(int row=first;row<=last;++row){
						bits|=wall_row_masks[category][row];
						if constexpr(Count)++wall_row_queries;
					}
					if constexpr(Count){if(!bits)++wall_row_rejected;wall_row_skipped+=list.size();}
					while(bits){
						const int slot=first_set_column(bits);bits&=bits-1;
						if constexpr(Count){++operation_counts.wall_candidates;--wall_row_skipped;}
						visit_wall(list[slot]);
					}
				}else{
					if constexpr(Count)operation_counts.wall_candidates+=list.size();
					for(int w:list)visit_wall(w);
				}
			}else{
				for(int w=0;w<static_cast<int>(walls.size());++w){
					if constexpr(Count)++operation_counts.wall_candidates;
					if(wall_eligible(bullet,walls[w]))visit_wall(w);
				}
			}
			if (has_boss_shield && bullet.team == 0) {
				if constexpr(Count)++operation_counts.boss_shield_candidates;
				if constexpr(Count)if(boss_envelope.enabled)++shield_bounds_queries[1];
				if(boss_envelope.rejects(sweep_low,sweep_high,travel,duration,delta)){
					if constexpr(Count)++shield_bounds_rejects[1];
				}else{
					const Vector2 relative_start = bullet.previous - boss_start;
					const Vector2 relative_travel = travel - boss_motion * (delta > 0.0f ? duration / delta : 0.0f);
					const float distance_squared=relative_start.length_squared();
					const float radius_squared=boss_radius_squared;
					if (distance_squared <= radius_squared) {
						contacts.push_back({0.0f, i, boss_shield_index, -1});
					} else if (const float dot=relative_start.dot(relative_travel);dot < 0.0f) {
						if constexpr(Count)++operation_counts.boss_shield_circle_tests;
						float hit;
						if(reuse_shield_terms){
							if constexpr(Count)++shield_term_reuses;
							hit=shield_circle_terms(relative_travel,distance_squared-radius_squared,dot);
						}else hit=circle_contact(relative_start,relative_travel,Vector2(),boss_radius);
						if (hit < infinity && hit <= body_time + 1e-6f)
							contacts.push_back({hit * duration, i, boss_shield_index, -1});
					}
				}
			}
			if (has_shield && bullet.team != 0) {
				if constexpr(Count)++operation_counts.player_shield_candidates;
				if constexpr(Count)if(player_envelope.enabled)++shield_bounds_queries[0];
				if(player_envelope.rejects(sweep_low,sweep_high,travel,duration,delta)){
					if constexpr(Count)++shield_bounds_rejects[0];
				}else{
					const Vector2 relative_start = bullet.previous - shield_start;
					const Vector2 relative_travel = travel - shield_motion * (delta > 0.0f ? duration / delta : 0.0f);
					// Filled shield: existing and newly spawned interior hostile shots
					// are contacts at time zero, before occupant damage is resolved.
					const float distance_squared=relative_start.length_squared();
					const float radius_squared=player_radius_squared;
					if (distance_squared <= radius_squared) {
						contacts.push_back({0.0f, i, shield_index, -1});
					} else if (const float dot=relative_start.dot(relative_travel);dot < 0.0f) {
						if constexpr(Count)++operation_counts.player_shield_circle_tests;
						float hit;
						if(reuse_shield_terms){
							if constexpr(Count)++shield_term_reuses;
							hit=shield_circle_terms(relative_travel,distance_squared-radius_squared,dot);
						}else hit=circle_contact(relative_start,relative_travel,Vector2(),shield_radius);
						if (hit < infinity && hit <= body_time + 1e-6f) {
							contacts.push_back({hit * duration, i, shield_index, -1});
						}
					}
				}
			}
		}
		if constexpr(Count)operation_counts.contacts_queued+=contacts.size();
		std::sort(contacts.begin(), contacts.end(), [&](const Contact &a, const Contact &b) {
			if constexpr(Count)++operation_counts.contact_sort_comparisons;
			if (a.time != b.time) {
				return a.time < b.time;
			}
			if (a.bullet != b.bullet) {
				return bullets[a.bullet].serial < bullets[b.bullet].serial;
			}
			return a.wall < b.wall;
		});
		float friendly_absorbed = 0;
		for (const Contact &contact : contacts) {
			if constexpr(Count)++operation_counts.contact_resolutions;
			Bullet &bullet = bullets[contact.bullet];
			if (contact.wall == boss_shield_index) {
				if (bullet.blocked || boss_mana <= 0.0f) continue;
				const float cost = std::clamp(bullet.damage, 1.0f, 3.0f);
				if (boss_mana < cost) { boss_mana = 0.0f; continue; }
				boss_mana -= cost;
				bullet.blocked = true;
				if (collect_impacts) {
					const Vector2 center = boss_start + boss_motion * (delta > 0.0f ? contact.time / delta : 0.0f);
					const Vector2 projectile = bullet.previous + bullet.velocity * contact.time;
					Vector2 outward = (projectile - center).normalized();
					if (outward.length_squared() < 1e-6f) outward = bullet.velocity.length_squared() > 1e-6f ? -bullet.velocity.normalized() : Vector2(0, -1);
					const bool interior = contact.time == 0.0f && projectile.distance_squared_to(center) < boss_config.x * boss_config.x;
					record_impact(interior ? projectile : center + outward * boss_config.x, outward, boss_shield_impact, interior ? -2 : -1);
				}
				continue;
			}
			if (contact.wall == shield_index) {
				if (bullet.blocked || shield_mana <= 0.0f) {
					continue;
				}
				const float cost = std::clamp(bullet.damage, 1.0f, 3.0f);
				if (shield_mana < cost) {
					shield_mana = 0.0f;
					continue;
				}
				shield_mana -= cost;
				bullet.blocked = true;
				if (collect_impacts) {
					const Vector2 center = shield_start + shield_motion * (delta > 0.0f ? contact.time / delta : 0.0f);
					const Vector2 projectile = bullet.previous + bullet.velocity * contact.time;
					Vector2 outward = (projectile - center).normalized();
					if (outward.length_squared() < 1e-6f) {
						outward = bullet.velocity.length_squared() > 1e-6f ? -bullet.velocity.normalized() : Vector2(0, -1);
					}
					const bool interior = contact.time == 0.0f && projectile.distance_squared_to(center) < shield.x * shield.x;
					record_impact(interior ? projectile : center + outward * shield.x, outward, player_shield_impact, interior ? -2 : -1);
				}
				continue;
			}
			Wall &wall = walls[contact.wall];
			if (!bullet.blocked && wall.hp > 0) {
				bullet.blocked = true;
				if (collect_impacts) {
					const auto &segment = segments[contact.segment];
					const Vector2 contact_center = bullet.previous + bullet.velocity * contact.time;
					if (is_arcane_shell(bullet.kind)) {
						record_shell_hit(bullet, contact_center, -1);
					}
					const float offset = std::clamp((contact_center - segment.start).dot(segment.axis), 0.0f, segment.length);
					record_impact(segment.start + segment.axis * offset, segment.axis, bullet.kind == 4 ? 7 : (bullet.kind == 1 ? 3 : 1), -1);
				}
				if (wall.team == 0) {
					friendly_absorbed += std::min(wall.hp, bullet.damage);
					if (bullet.kind == 1) {
						wall.marked_absorbed += bullet.damage;
					}
				}
				wall.hp -= bullet.damage;
				if (wall.hp <= 0.0001f) wall.hp = 0.0f;
			}
		}
		PackedFloat32Array result;
		const int hit_count = mixed_teams ? static_cast<int>(bodies.size()) : 2;
		const int shield_result = hit_count + static_cast<int>(walls.size()) * 2;
		result.resize(shield_result + (has_shield ? 1 : 0) + (has_boss_shield ? 1 : 0) + 1);
		float *values = result.ptrw();
		std::fill_n(values, hit_count, 0.0f);
		if (has_shield) {
			values[shield_result] = shield_mana;
		}
		if (has_boss_shield) values[shield_result + (has_shield ? 1 : 0)] = boss_mana;
		values[shield_result + (has_shield ? 1 : 0) + (has_boss_shield ? 1 : 0)] = friendly_absorbed;
		for (size_t i = 0; i < walls.size(); ++i) {
			values[hit_count + i] = walls[i].hp;
			values[hit_count + walls.size() + i] = walls[i].marked_absorbed;
		}
		float *player_values = nullptr;
		float *direct_values = nullptr;
		if (collect_impacts) {
			player_damage.resize(hit_count);
			player_damage.fill(0.0f);
			player_values = player_damage.ptrw();
			arcane_direct_damage.resize(hit_count);
			arcane_direct_damage.fill(0.0f);
			direct_values = arcane_direct_damage.ptrw();
		}
		size_t slot = 0;
		while (slot < bullets.size()) {
			if constexpr(Count)++operation_counts.removal_visits;
			const Bullet &bullet = bullets[slot];
			if (!bullet.blocked && bullet.target >= 0 && bullet.target < hit_count) {
				float damage = bullet.damage;
				bool shielded = false;
				if (mixed_teams) {
					const Vector4 unit = unit_data[bullet.target];
					const Vector2 facing(unit.y, unit.z);
					if (unit.w > 0.0f && -bullet.velocity.normalized().dot(facing) > 0.58f) {
						shielded = true;
						damage = damage > 0.0f ? std::max(1.0f, std::round(damage * (1.0f - unit.w))) : 0.0f;
						if (shield_contributions != nullptr && bullet.damage > 0.0f) {
							army_participation |= shield_contributions[bullet.target];
						}
					}
				}
				if (damage > 0.0f) army_participation |= bullet.army_contribution;
				values[bullet.target] += damage;
				if (bullet.target == 0) largest_player_hit = std::max(largest_player_hit, damage);
				if (collect_impacts) {
					if (bullet.player_owned) player_values[bullet.target] += damage;
					const Vector2 center = body_positions[bullet.target];
					const Vector2 projectile = bullet.previous.lerp(bullet.position, bullet.hit_fraction);
					const Vector2 point = shielded ? projectile : center + (projectile - center).normalized() * radius_for(bullet.target);
					int kind = bullet.kind == 4 ? 7 : bullet.target == 0 ? 4 : (shielded ? 5 : (bullet.kind == 2 ? 2 : 0));
					// Arcane Volley focus needs to identify its own landed shots.
					if (bullet.kind == arcane_bolt || bullet.kind == arcane_chain_source) {
						kind = shielded ? 9 : 8;
					}
					const bool shell = is_arcane_shell(bullet.kind);
					if (shell) {
						record_shell_hit(bullet, point, bullet.target);
						if (bullet.kind >= arcane_shell_relay && damage > 0.0f) chain_arrivals.append(point);
					}
					if (bullet.player_owned && (bullet.kind == arcane_bolt || bullet.kind == arcane_chain_source || (shell && bullet.kind < arcane_shell_relay))) {
						direct_values[bullet.target] += damage;
					}
					if (bullet.kind == arcane_chain_source && damage > 0.0f) {
						chain_hits.append(Vector4(point.x, point.y, bullet.target, bullet.damage));
						chain_velocities.append(bullet.velocity);
					}
					if (bullet.kind == arcane_chain_bolt && damage > 0.0f) {
						chain_arrivals.append(point);
					}
					record_impact(point, bullet.velocity.normalized(), kind, bullet.target);
				}
			}
			const Vector2 point = bullet.position;
			if (collect_impacts && bullet.kind == arcane_chain_bolt && !bullet.blocked) {
				const Vector2 tip = bullet.target >= 0 ? bullet.previous.lerp(point, bullet.hit_fraction) : point;
				if (bullet.previous.distance_squared_to(tip) > 0.01f) {
					chain_trails.append(Vector4(bullet.previous.x, bullet.previous.y, tip.x, tip.y));
				}
			}
			if (bullet.blocked || bullet.target >= 0 || bullet.life <= 0.0f ||
					!(bullet.kind==3&&std::isinf(bullet.life)&&arrow_field.has_area()?arrow_field:bounds).has_point(point)) {
				bullets[slot] = bullets.back();
				if constexpr(Count)++operation_counts.removed;
				bullets.pop_back();
			} else {
				++slot;
			}
		}
		return result;
	}

	PackedVector4Array get_chain_hits() const {
		return chain_hits;
	}

	PackedVector2Array get_chain_velocities() const { return chain_velocities; }
	PackedVector4Array get_chain_trails() const { return chain_trails; }
	PackedVector2Array get_chain_arrivals() const { return chain_arrivals; }
	float get_largest_player_hit() const { return largest_player_hit; }
	PackedFloat32Array get_player_damage() const { return player_damage; }
	PackedFloat32Array get_arcane_direct_damage() const { return arcane_direct_damage; }
	PackedVector4Array get_shell_hits() const { return shell_hits; }
	PackedVector4Array get_shell_profiles() const { return shell_profiles; }

	PackedFloat32Array get_impacts() const {
		PackedFloat32Array result;
		result.resize(impact_count * 6);
		float *data = result.ptrw();
		for (size_t i = 0; i < impact_count; ++i) {
			const auto &impact = impacts[i];
			data[0] = impact.point.x;
			data[1] = impact.point.y;
			data[2] = impact.axis.x;
			data[3] = impact.axis.y;
			data[4] = static_cast<float>(impact.kind);
			data[5] = static_cast<float>(impact.target);
			data += 6;
		}
		return result;
	}

	// Copies only hostile trajectories that can reach the tested neighborhood.
	PackedFloat32Array nearby_projectile_tracks(Vector2 center, float radius, int team, float seconds, int64_t body_id) const {
		PackedFloat32Array tracks;
		for (const Bullet &bullet : bullets) {
			if (bullet.team == team || bullet.damage <= 0.0f || bullet.blocked || bullet.life <= 0.0f || bullet.excluded_body == body_id) {
				continue;
			}
			const float duration = range_limited_duration(bullet, std::min(seconds, bullet.life));
			const Vector2 travel = bullet.velocity * duration;
			const Vector2 offset = bullet.position - center;
			const float reach = radius + bullet_radius;
			const float broad_radius = reach + travel.length();
			if (offset.length_squared() > broad_radius * broad_radius ||
					(offset.length_squared() > reach * reach && circle_contact(bullet.position, travel, center, reach) == infinity)) {
				continue;
			}
			tracks.append(bullet.position.x);
			tracks.append(bullet.position.y);
			tracks.append(bullet.velocity.x);
			tracks.append(bullet.velocity.y);
			tracks.append(duration);
		}
		return tracks;
	}

	int count_incoming(Vector2 center, float radius, int team, float seconds, int64_t body_id, int limit, bool prioritize_player) const {
		if (limit <= 0) return 0;
		int count = 0;
		const float reach = radius + bullet_radius;
		for (const Bullet &bullet : bullets) {
			if (bullet.team == team || bullet.damage <= 0.0f || bullet.blocked || bullet.life <= 0.0f ||
					(body_id != 0 && bullet.excluded_body == body_id)) continue;
			const Vector2 offset = bullet.position - center;
			const float duration = range_limited_duration(bullet, std::min(seconds, bullet.life));
			const Vector2 travel = bullet.velocity * duration;
			const float broad = reach + travel.length();
			if (offset.length_squared() > broad * broad) continue;
			if (offset.length_squared() <= reach * reach || (offset.dot(travel) < 0.0f &&
					circle_contact(bullet.position, travel, center, reach) < infinity)) {
				if (prioritize_player && bullet.player_owned) return limit;
				if (++count >= limit) return count;
			}
		}
		return count;
	}

	Vector2 incoming_direction(Vector2 center, int team) const {
		Vector2 threat;
		for (const Bullet &bullet : bullets) {
			if (bullet.team == team || bullet.position.distance_squared_to(center) > 600.0f * 600.0f) {
				continue;
			}
			const Vector2 offset = bullet.position - center;
			const Vector2 travel = bullet.velocity * std::min(0.6f, bullet.life);
			const float time = circle_contact(bullet.position, travel, center, 25.0f);
			if (offset.length_squared() > 100.0f * 100.0f && time < infinity) {
				threat += offset.normalized();
			}
		}
		return threat;
	}

	void replenish_stress(Rect2 visible) {
		while (bullets.size() < 20000) {
			const uint64_t i = stress_sequence++;
			const Vector2 point = visible.position + Vector2((i * 397) % static_cast<int>(visible.size.x), (i * 683) % static_cast<int>(visible.size.y));
			const float angle = static_cast<float>(i % 360) * 0.01745329252f;
			const Vector2 direction(std::cos(angle), std::sin(angle));
			spawn(point, direction * (180 + i % 280), i % 2, 3, 1.0f + (i % 200) * 0.01f);
		}
	}

	void set_arrow_field(Rect2 field){arrow_field=field;}
	void set_projectile_style_table(bool enabled){use_projectile_style_table=enabled;}
	bool projectile_style_table_enabled()const{return use_projectile_style_table;}
	void release_render_buffer_pool()const{
		for(auto& pair:render_buffer_pool)if(pair.initialized_capacity>=0)pair=RenderBufferPair{};
		render_buffer_slot=0;
		render_buffer_pool_suspended=false;
	}
	void set_render_buffer_pool(bool enabled){
		if(use_render_buffer_pool==enabled)return;
		use_render_buffer_pool=enabled;
		if(!enabled)release_render_buffer_pool();
	}
	bool render_buffer_pool_enabled()const{return use_render_buffer_pool;}
	bool render_buffer_pool_active()const{return use_render_buffer_pool&&!render_buffer_pool_suspended;}
	Array render_buffers(int instance_capacity,int pool_policy=-1) const {
		ThreadWork::Scope scope(work_profiling?&buffer_work:nullptr);
		RenderBufferPair temporary;
		// -1: production, 0: fresh reference, 1: guarded pool, 2: forced
		// pool for the held-snapshot copy-on-write safety test only.
		const bool pooled=(pool_policy<0?use_render_buffer_pool:pool_policy>0)
			&&(pool_policy==2||!render_buffer_pool_suspended)&&instance_capacity>0&&instance_capacity<=capacity;
		auto& pair=pooled?render_buffer_pool[render_buffer_slot]:temporary;
		if(pooled)render_buffer_slot=(render_buffer_slot+1)%render_buffer_pool.size();
		auto& current=pair.current;auto& previous=pair.previous;
		const bool same_capacity=pair.initialized_capacity==instance_capacity;
		const int tail_end=same_capacity?pair.previous_live:instance_capacity;
		if(!same_capacity){
			current.resize(instance_capacity * stride);
			previous.resize(instance_capacity * stride);
			if(work_profiling)buffer_resize_calls+=2;
		}
		const bool inspect_storage=pooled&&same_capacity;
		const float* current_before=inspect_storage?current.ptr():nullptr;
		const float* previous_before=inspect_storage?previous.ptr():nullptr;
		float *out=current.ptrw();
		float *old=previous.ptrw();
		const bool detached=inspect_storage&&(out!=current_before||old!=previous_before);
		if(work_profiling&&inspect_storage){
			if(out==current_before)++buffer_storage_reuses;else ++buffer_cow_relocations;
			if(old==previous_before)++buffer_storage_reuses;else ++buffer_cow_relocations;
		}
		const int live=std::min(instance_capacity,get_count());
		pair.initialized_capacity=instance_capacity;pair.previous_live=live;
		if(work_profiling)buffer_tail_rows_written+=std::max(0,tail_end-live);
		if(work_profiling){++buffer_calls;buffer_live_rows+=live;buffer_capacity_rows+=instance_capacity;buffer_bytes+=uint64_t(instance_capacity)*stride*2*sizeof(float);}
		// Keep the policy branch outside the hot loop. Unknown/custom kinds
		// use the same full style calculation as the reference.
		if(use_projectile_style_table){
			const auto& styles=projectile_styles();
			for(int i=0;i<live;++i){
				const auto& b=bullets[i];
				if(unsigned(b.kind)<projectile_style_kinds){
					const auto& style=styles[b.team==0?0:1][b.kind];
					std::copy_n(style.row.data(),stride,out);
					if(style.oriented){
						const Vector2 axis=b.velocity.normalized();
						out[0]=axis.x*style.length;out[1]=-axis.y*style.width;
						out[4]=axis.y*style.length;out[5]=axis.x*style.width;
					}
				}else{
					const auto style=projectile_style(b.team==0,b.kind,b.velocity);
					std::copy_n(style.row.data(),stride,out);
				}
				projectile_render_positions(b,out,old);
				out+=stride;old+=stride;
			}
		}else{
			// Diagnostic reference: original per-projectile formula for byte and cost A/B.
			for (int i = 0; i < live; ++i) {
				const bool friendly = bullets[i].team == 0;
				const Vector2 point = bullets[i].position;
				const Vector2 before = bullets[i].previous;
				const int kind = bullets[i].kind;
				const bool arcane = kind == arcane_bolt || kind == arcane_chain_source || kind == arcane_chain_bolt;
				const bool mage_orb=kind==31||kind==32;
				const float red = friendly && kind != 2 ? 0.28f : 1.0f;
				const float blue = friendly ? 1.0f : 0.40f;
				const float size = mage_orb ? 1.15f : kind == 2 ? 1.7f : (kind == 1 ? 1.3f : 1.0f);
				const bool streak = kind == 3 || kind == 4;
				const bool shell = is_arcane_shell(kind);
				const float shell_rank = shell ? static_cast<float>((kind - arcane_shell) % 4) : 0.0f;
				const bool blade = !friendly && kind == boss_blade;
				const Vector2 axis = (streak || arcane || shell || blade) ? bullets[i].velocity.normalized() : Vector2(1, 0);
				const float length = kind==3 ? 34.0f/10.5f : blade ? 4.6f : shell ? 3.0f + 0.44f * shell_rank : (arcane ? 2.65f : (streak ? 1.8f : size));
				const float width = kind==3 ? 10.0f/10.5f : blade ? 3.1f : shell ? 1.72f + 0.39f * shell_rank : (arcane ? 1.02f : (streak ? 0.38f : size));
				const bool crystal = kind == boss_crystal || kind == boss_sanctuary || kind == boss_wall;
				const bool boss_bullet = !friendly && ((kind >= boss_rain && kind <= boss_crystal) || kind == boss_sanctuary || kind == boss_ring || kind == boss_wall);
				const float atlas_tile = boss_bullet ? (crystal ? 7.0f : 6.0f) : (shell ? 2.0f + shell_rank : (arcane ? 1.0f : 0.0f));
				const float values[stride] = {axis.x * length, -axis.y * width, 0, point.x, axis.y * length, axis.x * width, 0, point.y,
					boss_bullet ? (kind == boss_wall ? 0.075f : kind == boss_sanctuary ? 0.627f : kind == boss_crystal ? 0.196f : kind == boss_rain ? 0.76f : 1.0f) : (shell ? 1.0f : (arcane ? 0.94f : (kind == 4 ? 1.0f : red))),
					boss_bullet ? (kind == boss_wall ? 0.851f : kind == boss_sanctuary ? 0.267f : kind == boss_crystal ? 0.541f : kind == boss_ring ? 0.514f : kind == boss_orb ? 0.090f : 0.26f) : (shell ? 1.0f : (arcane ? 0.82f : (kind == 1 ? 0.50f : 0.85f))),
					boss_bullet ? (kind == boss_wall ? 0.694f : kind == boss_sanctuary ? 0.961f : kind == boss_ring ? 0.110f : kind == boss_orb ? 0.235f : 1.0f) : (shell ? 1.0f : (kind == 4 ? 0.18f : blue)), kind==3 ? (friendly?0.9375f:0.8125f) : blade ? 0.0625f : 1.0f - atlas_tile * 0.125f};
				std::copy_n(values, stride, out);
				if(mage_orb){out[8]=kind==32?.25f:.72f;out[9]=kind==32?.82f:.48f;out[10]=kind==32?.65f:.96f;}
				std::copy_n(out, stride, old);
				old[3] = before.x;
				old[7] = before.y;
				out += stride;
				old += stride;
			}
		}
		// Invisible rows keep the original neutral payload. Avoid executing
		// the full projectile style and transform logic for unused capacity.
		// A retained pair already has neutral rows beyond its previous live count.
		// Only rows that became inactive need rewriting unless capacity changed.
		const float inactive[stride] = {1,0,0,0,0,1,0,0,0.28f,0.85f,1.0f,1.0f};
		for (int i = live; i < tail_end; ++i) {
			std::copy_n(inactive, stride, out);
			std::copy_n(inactive, stride, old);
			out += stride;
			old += stride;
		}
		Array buffers;
		buffers.push_back(current);
		buffers.push_back(previous);
		// A live backend may retain packets longer than a three-slot ring.
		// Never bypass COW. If a same-size write detached, avoid repeated
		// full-array copies for this active wave and release our pool refs.
		// The returned packet owns its refs; old submissions stay unchanged.
		if(detached&&pool_policy!=2){
			release_render_buffer_pool();
			render_buffer_pool_suspended=true;
		}
		return buffers;
	}
};

void initialize_magicwar(ModuleInitializationLevel level) {
	if (level == MODULE_INITIALIZATION_LEVEL_SCENE) {
		GDREGISTER_CLASS(BulletSimulation);
		GDREGISTER_CLASS(LegionMovement);
		GDREGISTER_CLASS(LegionSpriteBuffer);
		GDREGISTER_CLASS(ArmySpatialGrid);
		GDREGISTER_CLASS(ArmyQueries);
		GDREGISTER_CLASS(ArmySimulation);
		GDREGISTER_CLASS(BattleWorld);
		GDREGISTER_CLASS(RetainedTroopRenderer);
		GDREGISTER_CLASS(VillageActorPacket);
		GDREGISTER_CLASS(SceneryCandidateIndex);
		GDREGISTER_CLASS(SkeletonRuntime);
		GDREGISTER_CLASS(UnifiedTroopRenderer);
		GDREGISTER_CLASS(IndependentBattleHost);
		GDREGISTER_CLASS(CampaignResidentWorld);
		GDREGISTER_CLASS(CampaignMeleeWorld);
	}
}

void uninitialize_magicwar(ModuleInitializationLevel level) {
	if(level==MODULE_INITIALIZATION_LEVEL_SCENE) ArmyWorkers::shutdown();
}

extern "C" GDExtensionBool GDE_EXPORT magicwar_init(GDExtensionInterfaceGetProcAddress address,
		GDExtensionClassLibraryPtr library, GDExtensionInitialization *initialization) {
	GDExtensionBinding::InitObject init(address, library, initialization);
	init.register_initializer(initialize_magicwar);
	init.register_terminator(uninitialize_magicwar);
	init.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return init.init();
}
