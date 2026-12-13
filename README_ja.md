# Poros

[English](README.md)

ターミナルからファイルを登録し、macOS のフローティングパネルから Mail やブラウザへドラッグできます。旧 ClipScylf のクリップボード監視は廃止しました。

## ビルドと使い方

macOS 13 以降、Swift 5.9 以降と macOS SDK が必要です。リポジトリのルートで実行します。

```sh
swift test
./build.sh
./install.sh
export PATH="$HOME/.local/bin:$PATH"
d=$(mktemp -d /private/tmp/poros.XXXXXXXX) || exit 1
touch "$d/test file"
poros add -- "$d/test file"
poros list
poros clear
```

使い捨てのローカルファイル専用の試作版です。既存の Poros を終了してからビルドしてください。終了すると一覧は消えます。`~/Applications/Poros.app` の中に Poros と poros-cli があり、`~/.local/bin/poros` は後者へのリンクです。保存先は環境変数 POROS_APP_DIR と POROS_BIN_DIR で指定できます。更新時は終了後に再ビルドして `./install.sh upgrade`、削除時は終了後に `./install.sh uninstall` を同じ設定で実行します。シェルや Yazi の設定は変更しません。

[Yazi の設定](examples/yazi/README.md)では選択項目、未選択ならカーソル位置の項目を登録します。Finder のクリップボードにはコピーしません。[シェル補完と Helix](README.md#terminal-workflows)も参照してください。

最初の add でアプリが起動し、左下にミニパネルが表示されます。クリックすると一覧を開けます。複数行を選択してまとめてドラッグできます。

相対パスはコマンドを実行したディレクトリを基準に解決します。空白を含むパスは引用符で囲み、ハイフンで始まる名前の前には -- を指定してください。シンボリックリンクはリンク先を登録します。フォルダは1件として扱います。

重複した項目は先頭に移動します。最大20件を保持し、古い項目から一覧を外します。1回で20件を超える異なるパスを指定した場合や、読み取れない項目がある場合は全件を拒否します。list は JSON 配列を出力します。clear とアプリの終了は一覧だけを消去し、元ファイルには触れません。

## 権限と制限

このローカルビルドは App Sandbox を使用しません。フルディスクアクセスは要求しません。ターミナルの権限はアプリに引き継がれないため、保護された場所では登録やドラッグが失敗する場合があります。同じユーザーで動く他のプロセスも Unix ソケット経由で一覧を取得・変更できます。

[Yazi の設定例、終了コード、設計と手動検証手順](README.md)も参照してください。

## ローカル検証用のコマンド

`poros add --stdin0` は NUL で終わる UTF-8 パスを読み込みます。入力と JSON メッセージの上限はそれぞれ 128 KiB です。`poros show` は一覧を開き、`poros hide` は内容を保持して両パネルを隠します。起動するのは add と show のみです。`poros list --json` の id を `poros remove ID` に渡すとその項目だけを外せます。`poros status --json` は状態と件数を返します。終了コード 8 の場合は再実行前に一覧を確認してください。

ミニパネルからは全件をドラッグします。対象を確認してから一覧で選択してください。フルディスクアクセスは付与しないでください。両アプリで無効にした場合の受信データは未検証です。[検証手順](verification/README.md)を参照してください。
