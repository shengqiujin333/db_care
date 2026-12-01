import subprocess

out = "D:/mypro/beiwo2/AIP/evidence/sw_alarm_episode_d2_a4_20261202/38_clean_assembleDebug.log"
r = subprocess.run(
    ["cmd.exe", "/c", r"D:\mypro\beiwo2\AIP\dengbei_care\gradlew.bat", "clean", ":app:assembleDebug", "--offline"],
    cwd="D:/mypro/beiwo2/AIP/dengbei_care",
    capture_output=True, text=True, errors="replace",
)
with open(out, "w", encoding="utf-8") as fh:
    fh.write(r.stdout)
    if r.stderr:
        fh.write("\n---STDERR---\n")
        fh.write(r.stderr)
print("rc=", r.returncode, "stdout_bytes=", len(r.stdout), "stderr_bytes=", len(r.stderr))
