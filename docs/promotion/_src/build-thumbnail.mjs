import { readFile, writeFile } from "node:fs/promises";
import { createRequire } from "node:module";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const source = path.dirname(fileURLToPath(import.meta.url));
const repo = path.resolve(source, "../../..");
const runtimeModules = process.env.PITOOL_ARTIFACT_MODULES;
const require = createRequire(runtimeModules
  ? path.join(runtimeModules, "../pitool-slide.mjs")
  : import.meta.url);
const { Presentation, PresentationFile } = await import(
  pathToFileURL(require.resolve("@oai/artifact-tool")).href
);
const JSZip = require("jszip");

const output = process.argv[2] ?? path.join(source, "../process-insight-tool-thumbnail.pptx");
const width = 1280;
const height = 720;
const font = "Meiryo UI";
const color = {
  background: "#0C1E34",
  panel: "#13334B",
  border: "#31556D",
  foreground: "#F1FFFE",
  secondary: "#C0D9E4",
  accent: "#71E4E0",
};
const deck = Presentation.create({ slideSize: { width, height } });
deck.theme.defaultFont = font;
const slide = deck.slides.add();
slide.background.fill = color.background;

const box = (left, top, width, height) => ({ left, top, width, height });
function shape(name, geometry, position, fill, border = "none", stroke = 0) {
  return slide.shapes.add({
    name,
    geometry,
    position,
    fill,
    line: { style: "solid", fill: border, width: stroke },
  });
}
function label(name, text, position, size, fill, bold = false) {
  const item = shape(name, "textbox", position, "none");
  item.text = text;
  item.text.style = {
    typeface: font,
    fontSize: size + "pt",
    color: fill,
    bold,
    verticalAlignment: "middle",
    wrap: "none",
    autoFit: "none",
    insets: 0,
  };
}
async function image(relative, alt, position) {
  const bytes = await readFile(path.join(repo, relative));
  slide.images.add({
    blob: bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength),
    contentType: "image/png",
    alt,
    fit: "contain",
    position,
  });
}

shape("Analytical accent backdrop", "rect", box(600, 0, 680, height), {
  type: "gradient",
  gradientKind: "linear",
  angleDeg: 0,
  stops: [
    { offset: 0, color: color.background },
    { offset: 100000, color: "#194758" },
  ],
});
shape("Application frame", "roundRect", box(624, 186, 604, 393),
  color.panel, color.border, 1.5);
shape("Screenshot backing", "rect", box(636, 199, 580, 333), "#EFF5F9");

await image("app/assets/pitool-icon.png", "Process Insight Toolのアイコン",
  box(62, 62, 66, 66));
await image("docs/user-guide/images/57-results.png", "APC学習結果の画面例",
  box(636, 199, 580, 333));
label("Product name", "Process Insight Tool", box(147, 68, 430, 52), 25, color.foreground, true);
label("Title", "成膜・露光の", box(64, 211, 530, 72), 44, color.foreground, true);
label("Title continuation", "工程データ解析", box(64, 284, 534, 81), 48, color.accent, true);
label("Subtitle", "モデル学習・予測とSHAP解析", box(68, 403, 527, 43), 21, color.foreground);
label("Additional functions", "炉内補間と実験計画にも対応", box(68, 450, 527, 43), 21, color.secondary);
label("Panel heading", "APC学習結果の画面例", box(647, 539, 536, 32), 14, color.secondary);
slide.speakerNotes.text = [
  "Notes",
  "成膜・露光プロセスの機能紹介用サムネイル。通常版とPro版で共通する機能を記載しています。右側は手順書のAPC学習結果の画面例です。",
  "",
  "",
  "Sources",
  "Process Insight Tool README「できること」 https://github.com/rsakamoto-0824/standalone-analysis-app/blob/33f5337/README.md",
  "利用手順書のAPC学習結果 docs/user-guide/images/57-results.png",
];

const file = await PresentationFile.exportPptx(deck);
await file.save(output);

// The exporter sets the Latin theme font. Specify the Japanese font for other scripts as well.
const archive = await JSZip.loadAsync(await readFile(output));
const themes = Object.keys(archive.files).filter(name => /^ppt\/theme\/theme\d+\.xml$/.test(name));
for (const name of themes) {
  const xml = await archive.file(name).async("string");
  archive.file(name, xml.replace(/(<a:(?:ea|cs) typeface=")"/g, `$1${font}"`));
}
await writeFile(output, await archive.generateAsync({ type: "nodebuffer", compression: "DEFLATE" }));
