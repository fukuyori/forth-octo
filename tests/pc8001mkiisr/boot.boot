# Forth Octo のルートで実行する機種別統合試験。ROMは利用者が用意する。
MODEL 8001mk2sr
MODE n80sr
NO-DISK

TAPE "zig-out/pc8001mkiisr/octo.cmt"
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
WAIT "FORTH OCTO PC-8001MKIISR"

# 対話。英字はそのまま打つと大文字、SHIFT を押すと小文字になる。
TYPE "2 3 + ."
WAIT "2 3 + .5  OK"
TYPE "7 dup + ABC"
WAIT "abc  ?  OK"
TYPE "."
WAIT ". STACK UNDER FLOW !   OK"
TYPE "-32768 . cr 65535 ."
WAIT "-1  OK"

# 語の定義。二乗語を呼び、余分な値が残らないことも調べる。
TYPE ": sq dup * ;"
WAIT ": SQ DUP * ;  OK"
TYPE "7 sq ."
WAIT "7 SQ .49  OK"
TYPE "1 drop ."
WAIT "1 DROP . STACK UNDER FLOW !   OK"
