# Poros

[English](README.md) · [简体中文](README_zh-CN.md) · [MIT](LICENSE) · [検証記録](verification/README.md)

ターミナルからローカルファイルを追加するか、ローカルファイルや他アプリのファイルプロミスをフローティングパネルへドラッグして、コピー専用の時点スナップショット（`NSDragOperation.copy`）として登録できます。シェルフから他アプリへドラッグしたり、`poros put` でディレクトリへコピーしたりできます。一般クリップボードの監視や変更は行いません。

Poros は hann-solo の [clip-scylf](https://github.com/hnsol/clip-scylf) をフォークして始まりました。[GitHub 履歴アーカイブ](https://github.com/curedbylethe/poros/tree/forge-history)には、当初の Poros リポジトリの Issue とプルリクエストが保存されています。

![Poros デモ: Yazi でファイルを選択し ; y でステージングしてフローティングパネルから Finder へドラッグ転送する流れ](docs/assets/poros-demo.gif)

信頼できる単一ユーザーアカウントで通常のローカルファイルに使用してください。同じユーザーで動く他のプロセスはシェルフの取得・コピー・変更ができます。フルディスクアクセスはオフのまま使用してください。**Desktop**・**Documents**・**Downloads** から Poros へ直接ドラッグすると、macOS のフォルダ単位の「ファイルとフォルダ」確認が表示される場合があります。ドラッグ受領の確認状況は[検証記録](verification/README.md)を参照してください。

## 必要環境

- macOS 13 以降（グラフィカルセッション）
- Swift 5.9 以降（Xcode または Command Line Tools）

## Homebrew でインストール

```sh
brew tap curedbylethe/tap
brew install curedbylethe/tap/poros
```

Homebrew 7 では、先に `brew trust --formula curedbylethe/tap/poros` の実行を求められることがあります。Formula はお使いの Mac の Swift ツールチェーンでコンパイルし、アドホック署名します。Homebrew が実行中のバイナリを削除すると Poros は自動終了し、シェルフを破棄します。更新後に旧バージョンがディスクに残る場合は、その `poros quit` を実行するかメニューバーの **Quit Poros** から終了してください。

ソースビルド・保存先変更・更新・移動・削除は[インストールとライフサイクル（英語）](docs/installation.md)を参照してください。

## 最初の転送を試す

1. シェルフに1件分の空きがあることを確認し、一時ファイルを作成してステージングします。

   ```sh
   d=$(mktemp -d /private/tmp/poros.XXXXXXXX) || exit 1
   sample="sample ${d##*/}.txt"
   printf 'hello poros\n' > "$d/$sample"
   poros add -- "$d/$sample"
   printf '%s\n' "$sample"
   poros list --json
   ```

   `poros add` はフォーカスを奪わずにアプリを起動し、左下にミニパネルを表示します。
   表示されたサンプルのファイル名を JSON 出力で探し、その `id` の値を設定します。

   ```sh
   id='PASTE-SAMPLE-UUID-HERE'
   ```

2. パネルからのドラッグまたは CLI でサンプルを取り出します。
   - **ミニパネルからドラッグ:** ミニパネルをクリックするか `poros show` を実行して **Transfer manifest** を開きます。サンプルの行を選択してドラッグします。
   - **CLI でコピー:**
     ```sh
     mkdir "$d/export"
     poros put "$id" --to "$d/export"
     ```
3. サンプルのスナップショットと一時ディレクトリを削除します。

   ```sh
   poros remove "$id"
   rm -rf "$d"
   ```

`poros add` やドラッグ登録の後に元ファイルを編集・移動・削除しても、ステージ済みのスナップショットは変わりません。**Transfer manifest** やミニパネル（空の状態でもメニューバーの **Show mini window** で表示可能）へローカルファイルや Mail・Photos・Safari などのプロミスファイルをドラッグして登録することもできます。`clear` や `quit` は元ファイルには一切触れません。

## スナップショット動作と主なコマンド

`poros add` は元のパスを GUI へ渡さず、CLI が `DARWIN_USER_TEMP_DIR` 配下（`poros/spool/`）に APFS `fclonefileat` クローン（別ボリュームや非 APFS ローカルマウントでは最大 `128 MiB` の記述子コピー）を作成します。

- **通常ローカルファイルのみ:** シンボリックリンクはオープン時にリンク先を解決します（`MNT_LOCAL` 必須）。ディレクトリ・特殊ファイル・リモートボリュームは全件拒否されます（終了コード 7）。
- **保持期間と容量上限:** 最大20件・合計論理容量 `1 GiB`（`active + retired`）まで保持します。削除・クリア・退避した項目はドラッグ終了および削除から `30 秒` の猶予後に物理削除されます。通常終了時は即座に削除されます。
- **メタデータ方針:** `com.apple.quarantine` は保持し、`com.apple.ResourceFork`・カスタム拡張属性・ACL・変更不可/追記フラグは除去して権限 `0o400` で配置します。
- **主なコマンド:** `add [--stdin0 | --stdin --name NAME]`、`show`、`hide`、`clear`、`remove ID`、`quit`、`list [--json | --numbered]`、`put (SELECTION | --all) [--to DIR] [--as-dir NAME]`、`status [--json]`、`integration install yazi`、`integration doctor yazi`、`help`、`--version`。終了コード `8` の場合は再実行前に `poros list`（`put` の場合は出力先）を確認してください。

`poros put 1,3 --as-dir "My Export"` は、コピー先に新しいサブディレクトリを作成します。`--to DIR` で親ディレクトリを指定できます。`NAME` には単一のディレクトリ名を指定します。すべてのコピーが成功した時点でサブディレクトリが表示されます。同名の項目がある場合は失敗します。

## 対象別ドキュメント（英語）

- **利用者向け:** [CLI・シェルフリファレンス](docs/cli-reference.md) · [インストールとライフサイクル](docs/installation.md) · [Yazi 連携](examples/yazi/README.md)
- **連携開発者向け:** [ターミナルワークフローと連携ガイド](docs/integrations.md)
- **コントリビューター向け:** [アーキテクチャとセキュリティモデル](docs/architecture.md) · [開発・検証ガイド](docs/contributing.md) · [検証記録](verification/README.md) · [設計決定記録](verification/decision-record.md)
