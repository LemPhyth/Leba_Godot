"""Records Godot 4.6.3 GL Compatibility videos and stitches side-by-side MP4 comparisons against Ruffle original SWF."""
import subprocess
import sys
from pathlib import Path

WORKSPACE = Path(__file__).resolve().parents[2]
GODOT_DIR = WORKSPACE / "godot"
GODOT_EXE = WORKSPACE / "tools" / "Godot_v4.6.3-stable_mono_win64" / "Godot_v4.6.3-stable_mono_win64_console.exe"
RUFFLE_DIR = Path(r"C:\Users\24782\.gemini\antigravity\brain\cb80e1b5-ccf3-4157-a7d8-f56106bde3fe\scratch\ruffle_videos")
OUT_DIR = GODOT_DIR / "artifacts" / "leba_act08_systems" / "comparisons"
OUT_DIR.mkdir(parents=True, exist_ok=True)


def run(cmd: list[str], timeout: int = 180) -> None:
    print("RUN:", " ".join(cmd), flush=True)
    res = subprocess.run(cmd, timeout=timeout, text=True, capture_output=True)
    if res.stdout:
        print(res.stdout[-1500:], flush=True)
    if res.returncode != 0:
        print("STDERR:", res.stderr[-2000:], flush=True)
        raise RuntimeError(f"Command failed ({res.returncode}): {cmd[0]}")


def encode_raw(raw_path: Path, mp4_path: Path) -> None:
    run([
        "ffmpeg", "-y", "-loglevel", "error",
        "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", "550x400", "-r", "25",
        "-i", str(raw_path),
        "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "18", "-preset", "fast",
        str(mp4_path),
    ])


def stitch_side_by_side(orig_mp4: Path, godot_mp4: Path, out_mp4: Path) -> None:
    flt = (
        "[0:v]scale=550:400,pad=550:428:0:28:color=0x161820,"
        "drawtext=fontfile='C\\:/Windows/Fonts/arial.ttf':text='Original Flash (Ruffle)':"
        "fontcolor=0xffe066:fontsize=16:x=(w-text_w)/2:y=6[left];"
        "[1:v]scale=550:400,pad=550:428:0:28:color=0x161820,"
        "drawtext=fontfile='C\\:/Windows/Fonts/arial.ttf':text='Godot 4.6.3 GL Port':"
        "fontcolor=0x7ce8ff:fontsize=16:x=(w-text_w)/2:y=6[right];"
        "[left][right]hstack=inputs=2[v]"
    )
    run([
        "ffmpeg", "-y", "-loglevel", "error",
        "-i", str(orig_mp4), "-i", str(godot_mp4),
        "-filter_complex", flt, "-map", "[v]",
        "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "18", "-preset", "fast",
        "-r", "25", "-shortest",
        str(out_mp4),
    ])


def main() -> int:
    run([
        str(GODOT_EXE),
        "--rendering-method", "gl_compatibility",
        "--audio-driver", "Dummy",
        "--windowed", "--resolution", "550x400",
        "--path", str(GODOT_DIR),
        "--script", "res://tests/record_act08_videos.gd",
        "--", "--test-mode",
    ], timeout=180)

    pairs = [
        ("godot_ui_tour", "orig_ui_tour.mp4", "ui_tour_side_by_side.mp4"),
        ("godot_crt5_compare", "orig_crt5_compare.mp4", "crt5_normal_vs_cheat_side_by_side.mp4"),
    ]
    for stem, orig_name, sbs_name in pairs:
        raw_p = OUT_DIR / f"{stem}.rgb"
        godot_mp4 = OUT_DIR / f"{stem}.mp4"
        encode_raw(raw_p, godot_mp4)
        raw_p.unlink(missing_ok=True)
        stitch_side_by_side(RUFFLE_DIR / orig_name, godot_mp4, OUT_DIR / sbs_name)
        print("WROTE:", OUT_DIR / sbs_name, flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
