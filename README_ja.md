# Poros

[English](README.md)

ターミナルからローカルファイルをコピー専用の時点スナップショット（`NSDragOperation.copy`）として登録し、macOS のフローティングパネルから Mail やブラウザへドラッグできます。旧 ClipScylf のクリップボード監視は廃止しました。

**ローカル試作版です。** 信頼されたアカウント内の使い捨ての通常ファイルのみに使用してください。同じユーザーで動く他プロセスはソケット経由で一覧取得・変更できます。フルディスクアクセスは付与しないでください。FDA 無効環境での実際の受信先ドラッグ検証（Appendix B）は [decision-record.md](verification/decision-record.md) にて手動確認待ちです。

## スナップショット動作

`poros add` は元のパスを GUI へ渡さず、CLI が `DARWIN_USER_TEMP_DIR` 配下（`poros/spool/`）に APFS `fclonefileat` クローン（別ボリュームや非 APFS では最大 `128 MiB` の記述子コピー）でスナップショットを作成します。

- **コピー専用:** ドロップ先に渡されるのはセッション内のスナップショットであり、元のファイルは変更されません。
- **元ファイルからの独立:** 登録後に元ファイルを編集・移動・削除してもスナップショットは変化しません。同じパスを再登録すると新しい UUID で別スナップショットを作成します。
- **通常ローカルファイルのみ:** シンボリックリンクはオープン時にリンク先を解決します（`MNT_LOCAL` 必須）。ディレクトリ、特殊ファイル、リモートボリュームは拒否されます（終了コード 7）。ディレクトリ対応は今後の課題です。
- **保持期間と容量上限:** 削除・クリア・20件超過による退避時もドラッグ中はファイルを保持し、操作終了または削除から `30 秒` の猶予後に物理削除します。合計論理容量（`active + retired`）の上限は `1 GiB` です。アプリ終了時はすべて即座に破棄・削除されます。
- **メタデータ方針:** `com.apple.quarantine` は保持し、`com.apple.ResourceFork`、カスタム拡張属性、ACL、変更不可/追記フラグは除去して権限 `0o400` で配置します。

## Homebrew でインストール

```sh
brew tap curedbylethe/tap
brew install curedbylethe/tap/poros
```

Homebrew 7 では、先に `brew trust --formula curedbylethe/tap/poros` の実行を求められることがあります。Swift 5.9 以降が必要です。お使いの Mac で Poros をコンパイルし、アドホック署名します。Homebrew が実行中の Poros の実行ファイルを削除すると、Poros は自動終了します。更新後も旧バージョンがディスクに残る場合は、そのメニューから終了してください。終了すると一覧とスナップショットは消えます。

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

使い捨てのローカルファイル専用の試作版です。既存の Poros を終了してからビルドしてください。終了すると一覧とスナップショットは消えます。`~/Applications/Poros.app` の中に Poros と poros-cli があり、`~/.local/bin/poros` は後者へのリンクです。保存先は環境変数 POROS_APP_DIR と POROS_BIN_DIR で指定できます。更新時は終了後に再ビルドして `./install.sh upgrade`、削除時は終了後に `./install.sh uninstall` を同じ設定で実行します。シェルや Yazi の設定は変更しません。

[Yazi の設定](examples/yazi/README.md)では選択項目、未選択ならカーソル位置の項目を登録します。Finder のクリップボードにはコピーしません。[シェル補完と Helix](README.md#terminal-workflows)も参照してください。

最初の add でアプリが起動し、左下にミニパネルが表示されます。クリックすると一覧を開けます。複数行を選択してまとめてドラッグできます。

相対パスはコマンドを実行したディレクトリを基準に解決します。空白を含むパスは引用符で囲み、ハイフンで始まる名前の前には -- を指定してください。

最大20件を保持し、古い項目から一覧を外します。1回で20件を超える異なるパスを指定した場合や、読み取れない項目がある場合は全件を拒否します。`poros list` はファイル名の JSON 配列を出力し、`poros list --json` は `id`、`name`、`size`、`method` を返します（一時スプールパスや元パスは出力しません）。`clear` とアプリの終了は元ファイルには触れません。

## 権限と制限

GUI は App Sandbox および保護フォルダ権限やフルディスクアクセスを使用しません。CLI が開いたファイル記述子からスナップショットを作成するため、ターミナルが読み取れるデスクトップ等のファイルも GUI 側の追加権限なしでステージングできます。ただし同じユーザーで動く他のプロセスは Unix ソケット経由で一覧を取得・変更できます（`0700`/`0600` は他アカウントのみを分離します）。

[Yazi の設定例、終了コード、設計と手動検証手順](README.md)および [検証ドキュメント](verification/README.md)も参照してください。

## ローカル検証用のコマンド

`poros add --stdin0` は NUL で終わる UTF-8 パスを読み込みます。入力と JSON メッセージの上限はそれぞれ 128 KiB です。`poros show` は一覧を開き、`poros hide` は内容を保持して両パネルを隠します。起動するのは add と show のみです。`poros list --json` の id を `poros remove ID` に渡すとその項目だけを外せます。`poros status --json` は状態と件数を返します。プロトコル v3 に対応しており、旧バージョンとは再起動せずに終了コード 6 で拒否します。終了コード 8 の場合は再実行前に `poros list` を確認してください。

ミニパネルからは全件をドラッグします。対象を確認してから一覧で選択してください。フルディスクアクセスは付与しないでください。
