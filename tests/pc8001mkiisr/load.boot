# 図形4個の負荷プログラム。Forth Octo のルートで実行する。ROMは利用者が用意する。
# 60秒間動いて止まる。測定には、入力列を与えて記録する別の道具を使う。
MODEL 8001mk2sr
MODE n80sr
NO-DISK

TAPE "zig-out/pc8001mkiisr/test/load.cmt"
TIMEOUT 10000
WAIT "NEC N80SR-BASIC"
WAIT "Ok"
SLEEP 500
TYPE "CLEAR 200,&H8FFF"
SLEEP 500
TYPE "MON"
WAIT "*"
TYPE "L"
TIMEOUT 400000
WAIT-TAPE
SLEEP 500
TYPE "GC000"
TIMEOUT 10000
WAIT "LOAD D:DRAW"

# 描画だけの負荷。S は発音だけ、B は同時。
KEY d
TIMEOUT 70000
WAIT "LOAD END"
