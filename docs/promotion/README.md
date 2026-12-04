# Process Insight Tool 紹介素材

配布時の説明資料や紹介ページに使用できる素材です。

| 素材 | 用途 | サイズ |
|---|---|---|
| [機能紹介サムネイル](process-insight-tool-thumbnail.pptx) | 通常版とPro版に共通の機能を、APC学習結果の画面例とともに紹介 | PowerPoint、16:9、1枚 |
| [機能アーキテクチャ](process-insight-tool-architecture.drawio) | 全体像、データ取込とDB接続、モデル学習と予測、補間と実験計画、起動とWindows配布 | draw.io、5ページ |
| [機能アーキテクチャ（閲覧用HTML）](process-insight-tool-architecture.html) | 全体像と、通常版・Pro版の機能ごとの詳細図 | HTML、全14図 |
| [インフォグラフ](process-insight-tool-infographic.png) | モデリング、Swing Curve、炉内補間、SHAP解析、実験計画、評価・出力の全体像 | 1672 × 941 px |
| [グラレコ風サムネイル](process-insight-tool-sketchnote-thumbnail.png) | 紹介資料の表紙、動画・リンクのサムネイル | 1672 × 941 px |

PowerPointでは見出しと画像を編集できます。draw.ioではファイルを開いて、全体像の各ブロックから詳細ページへ移動できます。

HTMLをダウンロードしてブラウザーで開くと、左の目次から各図に切り替えられます。

従来のPNG紹介画像にはPro版専用のレジスト膜厚SHAPの近似・カーブ評価も含まれます。通常版とPro版の利用範囲は[README](../../README.md)で確認してください。PNG画像はいずれも約16:9で、PowerPoint等へ挿入する際は縦横比を保って配置してください。

構成図とPNG紹介画像は機能を説明する概念図です。機能の記述は[README](../../README.md)、[更新仕様](../ui-update.md)、[利用手順書](../user-guide/procedure-guide.html)に合わせています。Windows R2025bでのビルド・Runtime確認の状況は、[検証記録](../../verification.md)を参照してください。

PNG紹介画像の再制作・編集に使える[生成プロンプトと修正指示](image-prompts.md)を同梱しています。

## 名称と互換性

アプリの画面タイトルは `Process Insight Tool`、Windowsビルド時の実行ファイル名は `ProcessInsightTool.exe` です。既存の設定とログを引き継ぐため、`prefdir/StandaloneAnalysisApp/` の保存先、リポジトリのフォルダ名、`AnalysisApp.mlapp`、MATモデルの変数名は維持しています。既存の参考スクリーンショット・動画には撮影時の旧称が含まれます。
