#!/usr/bin/env python3
"""사운드 담당이 만든 소리 파일을 게임으로 가져온다(WAV → OGG).

  python tools/sync_audio.py [/mnt/project-files/sound/v0.2/wav]

- sfx_*.wav → assets/audio/sfx_*.ogg (앞뒤 무음을 잘라 반응이 늦지 않게 한다)
- music_<이름>_loop.wav가 있으면 그것을, 없으면 music_<이름>.wav를 마디 경계에서 잘라 → assets/audio/music_<이름>.ogg
게임은 assets/audio에 파일이 있으면 그걸 틀고, 없으면 코드로 만든 임시음을 튼다(src/sound/sfx.gd).
"""
import subprocess, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = Path(sys.argv[1] if len(sys.argv) > 1 else "/mnt/project-files/sound/v0.2/wav")
DST = ROOT / "assets/audio"
# 반복 파일이 없을 때 자를 길이(초): 3박자 × 마디 수 × 한 박 길이
BARS = {"calm": 16 * 3 * 60 / 150, "battle": 14 * 3 * 60 / 176, "casino": 14 * 3 * 60 / 138}


def ff(args):
    subprocess.run(["ffmpeg", "-v", "error", "-y"] + args, check=True)


def main():
    DST.mkdir(parents=True, exist_ok=True)
    n = 0
    for f in sorted(SRC.glob("sfx_*.wav")):
        ff(["-i", str(f), "-af", "silenceremove=start_periods=1:start_threshold=-55dB,areverse,silenceremove=start_periods=1:start_threshold=-60dB,areverse",
            "-c:a", "libvorbis", "-q:a", "5", str(DST / (f.stem + ".ogg"))])
        n += 1
    for name, sec in BARS.items():
        loop = SRC / f"music_{name}_loop.wav"
        if loop.exists():
            ff(["-i", str(loop), "-c:a", "libvorbis", "-q:a", "4", str(DST / f"music_{name}.ogg")])
        elif (SRC / f"music_{name}.wav").exists():
            ff(["-i", str(SRC / f"music_{name}.wav"), "-t", f"{sec:.4f}", "-af", f"afade=t=out:st={sec - 0.03:.4f}:d=0.03",
                "-c:a", "libvorbis", "-q:a", "4", str(DST / f"music_{name}.ogg")])
        n += 1
    # 전투 강도 층(사운드 담당 v0.2 루프): i1 = 보스 층, i2 = 마지막 10초
    for name in ("battle_i1", "battle_i2"):
        loop = SRC / f"music_{name}_loop.wav"
        if loop.exists():
            ff(["-i", str(loop), "-c:a", "libvorbis", "-q:a", "4", str(DST / f"music_{name}.ogg")])
            n += 1
    (DST / "출처.txt").write_text(f"사운드 담당 시안에서 가져옴: {SRC}\n다시 가져오려면 python tools/sync_audio.py <wav 폴더>\n", encoding="utf-8")
    print(f"{n}개 가져옴 → {DST.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
