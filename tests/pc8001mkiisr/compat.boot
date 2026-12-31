# 試験ファイル（tests/compat、tests/core の描画以外）の実行と照合。Forth Octo のルートで実行する。ROMは利用者が用意する。
# 対象外のケースは zig-out/pc8001mkiisr/test/compat.txt に記される。
MODEL 8001mk2sr
MODE n80sr
NO-DISK

TAPE "zig-out/pc8001mkiisr/test/compat-data.cmt"
TIMEOUT 10000
WAIT "NEC N80SR-BASIC"
WAIT "Ok"
SLEEP 500
TYPE "CLEAR 200,&H8FFF"
SLEEP 500
TYPE "MON"
WAIT "*"
# 試験データを読み、次にイメージを読む。
TYPE "L"
TIMEOUT 400000
WAIT-TAPE
TAPE "zig-out/pc8001mkiisr/test/compat.cmt"
SLEEP 200
TYPE "L"
WAIT-TAPE
SLEEP 500
TYPE "GC000"
TIMEOUT 60000
WAIT "TEXT TEST PASSED"
