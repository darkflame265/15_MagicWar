from pathlib import Path
import argparse
import hashlib
import os
import shutil
import subprocess
import sys
from local_art import INSTALL, ROOT, status
REPOS={
"DeepBeepMeep/Flux2":("05915f948591ad870175c95958de0b411ad5aacc",[
("flux2_vae.safetensors",336211292,"868fe7b343cc8f3a19dbcfcafbc3d5f888802be3f89bd81b65b3621a066ce8f3"),
("flux-2-klein-4b_quanto_bf16_int8.safetensors",4072546826,"3c4090e193ffafc6db33ebb1b37a06cde0e7d65ef92236518b09f8d4c611b060")]),
"DeepBeepMeep/Z-Image":("86cb9e4af782847d992630c1f3a1e786a76df4fd",[
("Qwen3/added_tokens.json",707,None),("Qwen3/chat_template.jinja",4168,None),("Qwen3/config.json",726,None),("Qwen3/generation_config.json",214,None),("Qwen3/merges.txt",1671853,None),("Qwen3/special_tokens_map.json",613,None),("Qwen3/tokenizer.json",11422654,"aeb13307a71acd8fe81861d94ad54ab689df773318809eed3cbe794b4492dae4"),("Qwen3/tokenizer_config.json",9732,None),("Qwen3/vocab.json",2776833,None),("Qwen3/qwen3_quanto_bf16_int8.safetensors",4414004409,"9cf81c0990491ba3cee10b5f57792bcb73b056deea13962f8137989e3eebf6de")])}
def verify(p,n,h):
    if p.stat().st_size!=n:
        raise ValueError("size mismatch: "+str(p))
    if h:
        with p.open("rb") as f:
            actual=hashlib.file_digest(f,"sha256").hexdigest()
        if actual!=h:
            raise ValueError("digest mismatch: "+str(p))

def check_play():
    if (ROOT/"performance_reports/ai_concurrent_play.lock").exists():
        raise RuntimeError("concurrent play")

def run(install):
    from huggingface_hub import hf_hub_download
    dest_root=(install/"ckpts").resolve()
    if dest_root!=install/"ckpts" or not dest_root.is_dir():
        raise ValueError("checkpoint directory missing or redirected")
    remaining=sum(n for _,files in REPOS.values() for name,n,_ in files
                  if not (dest_root/name).exists())
    if shutil.disk_usage(dest_root).free<remaining+2*1024**3:
        raise ValueError("insufficient disk capacity")
    for repo,(rev,files) in REPOS.items():
        for name,n,h in files:
            check_play()
            dest=dest_root/name
            if dest.resolve()!=dest or not dest.is_relative_to(dest_root):
                raise ValueError("checkpoint path redirected")
            if dest.exists():
                verify(dest,n,h)
                print("PRESENT",name,flush=True)
                continue
            print("DOWNLOAD",name,n,flush=True)
            p=Path(hf_hub_download(repo,filename=name,revision=rev,
                                   local_dir=dest_root,token=False,etag_timeout=20))
            if p.resolve()!=dest:
                raise ValueError("unexpected downloaded path")
            verify(p,n,h)
            print("VERIFIED",name,flush=True)

def main():
    p=argparse.ArgumentParser(description="Install pinned WanGP FLUX.2 Klein 4B pilot files; no paid API.")
    p.add_argument("--install",type=Path,default=INSTALL)
    p.add_argument("--download",action="store_true",required=True)
    p.add_argument("--timeout",type=int,default=180)
    p.add_argument("--worker",action="store_true",help=argparse.SUPPRESS)
    a=p.parse_args()
    install=a.install.resolve()
    check_play()
    info=status(install)
    if not info["api_present"] or len(info["python_candidates"])!=1:
        raise ValueError("expected one existing WanGP installation/environment")
    if a.worker:
        run(install)
        return 0
    if not 30<=a.timeout<=600:
        raise ValueError("bounded download timeout must be 30..600 seconds")
    env=dict(os.environ,HF_HUB_DOWNLOAD_TIMEOUT="30",HF_HUB_DISABLE_PROGRESS_BARS="1",
             HF_HUB_DISABLE_IMPLICIT_TOKEN="1",PYTHONUNBUFFERED="1")
    try:
        result=subprocess.run([info["python_candidates"][0],"-B",str(Path(__file__).resolve()),
                               "--install",str(install),"--download","--worker"],
                              cwd=str(ROOT),env=env,timeout=a.timeout,
                              creationflags=getattr(subprocess,"BELOW_NORMAL_PRIORITY_CLASS",0))
        return result.returncode
    except subprocess.TimeoutExpired:
        print("INSTALL_BOUNDED_TIMEOUT: completed verified files retained; partial transfer may resume")
        return 124

if __name__=="__main__":
    raise SystemExit(main())
