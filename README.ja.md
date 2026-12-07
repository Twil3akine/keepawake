<div align="center">

# keepawake

**Wi-Fi接続中のMacBookを、蓋を閉じても使える状態に保つ。**
*スリープと低電力モードを自動で切り替えるmacOS向け軽量CLI＋Swift常駐ウォッチャー。*

[![Platforms](https://img.shields.io/badge/Platform-macOS-111111?style=flat-square&logo=apple&logoColor=white)](#インストール)
[![Swift](https://img.shields.io/badge/Watcher-Swift%20%2B%20IOKit-F05138?style=flat-square&logo=swift&logoColor=white)](src/keepawake-watch.swift)
[![License](https://img.shields.io/github/license/Twil3akine/keepawake?style=flat-square&color=blue)](LICENSE)

[English](README.md) · **日本語**

</div>

---

## 概要

`pmset disablesleep 1`や`caffeinate -dimsu`でMacBookをクラムシェル状態のまま起こし続けると、画面描画やフル性能CPUが動き続けてバッテリーを消耗しやすい。また、オフラインのままカバンに入れてしまうと発熱の原因になる。

**keepawake**は`launchd`、`caffeinate -is`、そして`CoreWLAN`と`IOKit`を使った軽量なSwiftウォッチャーを組み合わせ、蓋を閉じたままの裏作業を安全に扱えるようにする。

- **Wi-Fi接続中**: システムスリープを無効にし、`caffeinate`のアサーションを維持する。蓋を閉じると画面を消灯し、低電力モードへ切り替える。
- **Wi-Fi切断中**: watcherを動かしたままシステムスリープを許可し、`caffeinate`のアサーションを解除する。
- **蓋を開く、またはWi-Fiを切断**: `keepawake`が有効にした低電力モードを解除する。
- **常時起動**: launchdがログイン時にサービスを起動し、workerが終了した場合も再起動する。`keepawake close`を実行すると、再度起動するか次回ログインするまで停止する。
- **安全な終了処理**: `launchctl`と`lockf`で排他制御し、終了時に必ず`pmset`の設定を元に戻す。

---

## 使い方

```bash
keepawake open    # 蓋を閉じてもMacをスリープさせずにバックグラウンドで維持する
keepawake status  # サービス稼働状態とスリープ設定を表示する
keepawake close   # サービスを停止してスリープを許可する
```

---

## インストール

### 1. パスワードなしでの`pmset`実行を許可（必須）

`sudo visudo -f /etc/sudoers.d/keepawake`で以下の設定を追加する（`<username>`は自分のmacOSユーザー名に置き換える）。

```text
<username> ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 1
<username> ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0
<username> ALL=(root) NOPASSWD: /usr/bin/pmset -a lowpowermode 1
<username> ALL=(root) NOPASSWD: /usr/bin/pmset -a lowpowermode 0
```

### 2. ビルドとインストール

#### 通常のmacOS（`make`）

```bash
git clone https://github.com/Twil3akine/keepawake.git
cd keepawake
make install
```

`~/.local/bin`にパスが通っていることを確認する。Fish用の補完ファイルは`completions/keepawake.fish`にある。

#### Nix / nix-darwin

`pkgs.callPackage`で`nix/keepawake.nix`を読み込む。

```nix
keepawake = pkgs.callPackage ./nix/keepawake.nix {
  homeDirectory = "/Users/<username>";
};
```

---

## ライセンス

[MIT License](LICENSE)のもとで公開している。
