<div align="center">

# keepawake

**蓋を閉じたMacBookを、安全かつ省電力に起こし続ける。**  
*自動低電力モード切替とWi-Fi連動の自動停止を備えた、macOS向け軽量CLI＋Swift常駐ウォッチャー。*

[![Platforms](https://img.shields.io/badge/Platform-macOS-111111?style=flat-square&logo=apple&logoColor=white)](#インストール)
[![Swift](https://img.shields.io/badge/Watcher-Swift%20%2B%20IOKit-F05138?style=flat-square&logo=swift&logoColor=white)](src/keepawake-watch.swift)
[![License](https://img.shields.io/github/license/Twil3akine/keepawake?style=flat-square&color=blue)](LICENSE)

[English](README.md) · **日本語**

</div>

---

## 概要

`pmset disablesleep 1`や`caffeinate -dimsu`でMacBookをクラムシェル状態のまま起こし続けると、画面描画やフル性能CPUが動き続けてバッテリーを消耗しやすい。また、オフラインのままカバンに入れてしまうと発熱の原因になる。

**keepawake**は`launchd`、`caffeinate -is`、そして`CoreWLAN`と`IOKit`を使った軽量なSwiftウォッチャーを組み合わせ、蓋を閉じたままの裏作業を安全に扱えるようにする。

- **蓋を閉じた＋Wi-Fi接続中**: SSHやビルド、[Kagamina](https://github.com/Twil3akine/Kagamina)などの裏作業を維持したまま、即座に画面を消灯（`pmset displaysleepnow`）して低電力モードへ切り替える。
- **蓋を開いた**: 低電力モードを元の状態へ自動で戻す。
- **蓋を閉じた＋Wi-Fiオフ**: `keepawake`を自動で終了してスリープを許可するため、カバンの中で暴走しない。
- **安全な終了処理**: `launchctl`と`lockf`で排他制御し、終了時に必ず`pmset`の設定を元に戻す。

---

## 使い方

```bash
keepawake open    # 蓋を閉じてもMacをスリープさせずにバックグラウンドで維持する
keepawake status  # 稼働状態を表示する
keepawake close   # keepawakeを終了してスリープを許可する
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
