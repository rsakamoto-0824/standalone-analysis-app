"""起動画面（app/startup_splash.html）と同じデザインの静止画を、exe とインストーラーの起動画像として作る。

exe をダブルクリックしてから MATLAB Runtime が立ち上がるまでの間は、MATLAB の画面（uihtml）をまだ出せない。
その間は MATLAB Compiler の起動画像（ExecutableSplashScreen・InstallerSplash）が出るため、ここにアイコンではなく
起動画面と同じ絵を出す。MATLAB Compiler は画像を 400 × 400 px に縮めて出すので、最初から正方形で作る
（横長のまま渡すと縦横の比が崩れる）。

作るもの（app/assets）：
  pitool-splash.png      通常版
  pitool-pro-splash.png  Pro 版（右上に「Pro」を表示）

実行：python3 app/assets/_src/render_startup_splash.py
Google Chrome（または Microsoft Edge）のヘッドレス実行で HTML を撮る。Python の標準ライブラリだけで動く。
"""

import shutil
import struct
import subprocess
import tempfile
from pathlib import Path

ASSETS = Path(__file__).resolve().parent.parent
APP = ASSETS.parent
SOURCE = APP / "startup_splash.html"
SPLASH_SIZE = 400  # MATLAB Compiler が縮める大きさ（正方形）
OUTPUTS = {"standard": "pitool-splash.png", "pro": "pitool-pro-splash.png"}
BROWSERS = (
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    "/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge",
    r"C:\Program Files\Google\Chrome\Application\chrome.exe",
    r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
)

# 静止画用の上書き：ヘッドレスのブラウザは窓を 400 px より広く取ることがあるため、ページ自体を 400 × 400 px に固定する。
# 正方形に収まるように縦に余裕を持たせ、アニメーションは「計測データ」が光った瞬間で止める。
STILL_CSS = """
html, body { width: 400px; height: 400px; min-height: 0; overflow: hidden; }
main { width: 400px; padding: 0 26px; }
header { position: relative; gap: 14px; }
.brand-icon { width: 66px; height: 66px; }
h1 { font-size: 27px; }
header p { font-size: 13px; }
#edition { position: absolute; top: -34px; right: 0; margin: 0; }
.process { grid-template-columns: 1fr 22px 1fr 22px 1fr; margin: 40px 0 34px; }
.step { height: 112px; font-size: 13px; animation: none; }
.step:nth-of-type(1) { border-color: #64babd; }
.wire::after { animation: none; left: 50%; margin-left: -2.5px; }
.wire:nth-of-type(4)::after { opacity: .35; }
.track::after { animation: none; transform: translateX(110%); }
"""


def find_browser():
    for candidate in BROWSERS:
        if Path(candidate).is_file():
            return candidate
    for name in ("google-chrome", "chromium", "msedge"):
        found = shutil.which(name)
        if found:
            return found
    raise SystemExit("Google Chrome または Microsoft Edge が見つかりません。")


def still_html(edition):
    html = SOURCE.read_text(encoding="utf-8")
    base = f'<base href="{APP.as_uri()}/">'
    style = f"<style>{STILL_CSS}</style>"
    html = html.replace("<head>", f"<head>\n{base}", 1).replace("</head>", f"{style}\n</head>", 1)
    if edition == "pro":
        # 画面では MATLAB が setup() に版を渡して「Pro」を出す。静止画では最初から出しておく。
        html = html.replace('<span id="edition" hidden>', '<span id="edition">', 1)
    return html


def png_size(path):
    with open(path, "rb") as file:
        header = file.read(24)
    return struct.unpack(">II", header[16:24])


def render(browser, edition, work_folder):
    page = work_folder / f"splash_{edition}.html"
    page.write_text(still_html(edition), encoding="utf-8")
    output = ASSETS / OUTPUTS[edition]
    subprocess.run(
        [browser, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1",
         "--allow-file-access-from-files", f"--window-size={SPLASH_SIZE},{SPLASH_SIZE}",
         f"--screenshot={output}", page.as_uri()],
        check=True, capture_output=True, timeout=60)
    if png_size(output) != (SPLASH_SIZE, SPLASH_SIZE):
        raise SystemExit(f"{output.name} の大きさが {SPLASH_SIZE} × {SPLASH_SIZE} px になりませんでした：{png_size(output)}")
    print(f"作成：{output.relative_to(APP.parent)}")


def main():
    browser = find_browser()
    with tempfile.TemporaryDirectory() as folder:
        for edition in OUTPUTS:
            render(browser, edition, Path(folder))


if __name__ == "__main__":
    main()
