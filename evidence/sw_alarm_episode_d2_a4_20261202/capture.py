import subprocess, sys

# usage: python capture.py <out_file> <program> [args...]
out = sys.argv[1]
cmd = sys.argv[2:]
r = subprocess.run(cmd, capture_output=True, text=True, errors="replace")
with open(out, "w", encoding="utf-8") as fh:
    fh.write(r.stdout)
    if r.stderr:
        fh.write("\n---STDERR---\n")
        fh.write(r.stderr)
print(f"rc={r.returncode} out={out} bytes={len(r.stdout)}")
