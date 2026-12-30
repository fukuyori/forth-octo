# PC-8001mkIISR 試作のアセンブラと起動形式

2026-12-30　P1b / #4360

Z80版の最小試作には **SjASMPlus 1.24.1** を使う。アセンブル結果を生バイナリで保存し、Zig製ツールで機械語用の CMT に変換する。PC8001emu では PC-8001mkIISR の N80SR モードを指定し、ディスクを切り離して試験する。

## アセンブラ

[公式リリース](https://github.com/z00m128/sjasmplus/releases/tag/v1.24.1)には Windows 用の配布物がある。[公式マニュアル](https://z00m128.github.io/sjasmplus/documentation.html)に従い、1回の呼び出しで機械語、シンボル表、リストを生成する。疑似命令による意図しない命令列の展開を避けるため、試作では `--nofakes` を指定する。アセンブラは [BSD-3-Clause](https://github.com/z00m128/sjasmplus/blob/v1.24.1/LICENSE.md) の外部開発ツールとして使用し、Forth Octo に同梱しない。

以下は P3 で作成するファイル名を使った PowerShell の実行例。Forth Octo のルートから実行する。

```powershell
New-Item -ItemType Directory -Force build | Out-Null
sjasmplus --nofakes --raw=build/octo.bin --sym=build/octo.sym --lst=build/octo.lst platform/pc8001mkiisr/main.asm
if ($LASTEXITCODE -ne 0) { throw 'Z80 assembly failed' }
```

## 工程と試験の区分

- P1b ではツールと起動手順案（#4360）、エミュレーターとクロック（#4361）、実効RAMの見積り（#4362）、[計画書](development-plan.ja.md)第6節の機種別測定条件と上限値（#4363）を記録する。
- P3 の #4370 では手順1～2の配置・生成物をROM不要の公開試験で検査する。手順3以降はROMを使う機種別統合試験として、#4370 で読込と実行開始、#4371 で対話入出力を実証する。両試験の判定は別々に残す。

## 起動までの手順と判定

1. #4362 のメモリ調査で配置可能な RAM を決める。先頭アドレスと実行開始アドレスを別々のラベルで管理し、シンボル表から取得する。連続した1領域を使い、バイナリ長と配置範囲の一致、入口が領域内にあることを検査する。
2. #4370 でテープの機械語レコード仕様を資料と独自の短い試験データで照合し、読込先を持つ CMT を生成する。生バイナリの拡張子を変更するだけでは読込情報を付加できない。
3. [PC8001emu の CLI](https://github.com/fukuyori/PC8001emu/blob/main/docs/cli.md) からテープを装着する。PC8001emu のルートから以下を実行する。例では PC8001emu と forth-octo を同じ親ディレクトリに置く。別の配置では生成した CMT のパスを指定する。SR には YM2203 対応の Sigma と利用者が用意した機種別 ROM が必要になる。

```powershell
sigma pc8001.fs --model 8001mk2sr --mode n80sr --no-disk --tape ../forth-octo/build/octo.cmt
```

4. [媒体検証記録](https://github.com/fukuyori/PC8001emu/blob/main/docs/mk2-sr-media-validation.md) は SR の BASIC テープ往復を扱う。機械語の読込・実行については #4370 で N80SR のモニター操作と入口への制御移行を確かめる。初代機の操作例をそのまま流用しない。
5. 起動操作を [起動スクリプト](https://github.com/fukuyori/PC8001emu/blob/main/docs/boot-script.md) に記録する。`WAIT-TAPE` はモーター停止を示す。起動判定には、入力中に現れない Forth Octo 独自の起動メッセージをテキスト画面で検出する。次いで #4371 で対話入出力を試験する。

## 選定時の状態

PowerShell のコマンド検索で `sigma` を検出した。`sjasmplus`、`pasmo`、`z80asm` は PATH 上に見つからなかった。今回の選定は資料に基づく。#4361 でエミュレーターの動作条件を調べ、#4370 でツールの版、生成物のバイト列、CMT 読込と起動の結果を記録する。
