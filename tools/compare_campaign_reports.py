"""Summarize actual campaign fixtures; never mix hidden rendering or caps."""
import argparse
import json
from pathlib import Path
from statistics import mean

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", type=Path, default=Path("performance_reports"))
    ap.add_argument("--latest", action="store_true", help="Latest report per stage/count/mode/cap")
    args = ap.parse_args()
    reports = []
    for path in sorted(args.root.glob("battle_*campaign*.json")):
        d = json.loads(path.read_text(encoding="utf-8-sig"))
        if "campaign_stage" in d.get("metadata", {}) and d.get("frame_rows"):
            reports.append((path,d))
    if args.latest:
        latest = {}
        for path,d in reports:
            m = d["metadata"]
            latest[(m["campaign_stage"],d["initial_units"],m["campaign_mode"],m["fps_cap"],m.get("campaign_frozen",False),m.get("campaign_headless",False))] = (path,d)
        reports = list(latest.values())
    print("stage,mode,initial,cap,release,window,visible_min,visible_mean,visible_max,alive_min,alive_max,bullets_peak,fps,p50,p95,p99,over8.33_pct,ticks,sim_hz,physics_mean,physics_p99,ai_per_tick,body_collect_per_tick,move_per_tick,target_per_tick,render_prepare_per_frame,render_submit_per_frame,snapshot_per_tick,render_cpu,render_gpu,boss_hp,player_hp,report")
    for path,d in sorted(reports,key=lambda p:(p[1]["metadata"]["campaign_stage"],p[1]["initial_units"],p[1]["metadata"]["campaign_mode"],p[1]["metadata"]["fps_cap"])):
        m=d["metadata"]; f=d["metrics"]; fr=f["frame_interval"]; rows=d["frame_rows"]; ticks=f.get("physics_total",{}).get("samples",0); frames=fr["samples"]
        v=[r["visible_drawn"] for r in rows]; total=lambda k,den:f.get(k,{}).get("total_ms",0)/max(1,den)
        first,last=rows[0],rows[-1]; hz=(last["completed_ticks"]-first["completed_ticks"])/max(.00001,last["elapsed_s"]-first["elapsed_s"])
        values=[m["campaign_stage"],m["campaign_mode"],d["initial_units"],m["fps_cap"],not m["debug_build"],m["window"].replace(",","x"),min(v),mean(v),max(v),d["min_units"],d["peak_units"],d["peak_bullets"],fr["avg_fps"],fr.get("p50_ms",0),fr["p95_ms"],fr["p99_ms"],100*fr["over_8_33_ms"]/frames,ticks,hz,total("physics_total",ticks),f.get("physics_total",{}).get("p99_ms",0),total("battle_ai_total",ticks),total("body_collection",ticks),total("campaign_movement_collision",ticks),total("campaign_target_search",ticks),total("troop_culling_cpu",frames),total("troop_draw_slice_cpu",frames),total("campaign_snapshot_build",ticks),total("render_server_cpu",frames),total("render_server_gpu",frames),m.get("campaign_boss_hp"),m.get("campaign_player_hp"),path.name]
        if m.get("campaign_frozen", False):
            values[1] += "_frozen"
        if m.get("campaign_headless", False):
            values[1] += "_headless"
            # Dummy rendering supplies no presentation FPS or GPU samples.
            for index in (12, 13, 14, 15, 16, 28, 29):
                values[index] = ""
        print(",".join(f"{x:.3f}" if isinstance(x,float) else str(x) for x in values))
if __name__=="__main__":
    main()
