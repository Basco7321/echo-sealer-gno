#!/bin/bash
# 폰 지갑 서명 묶음을 다시 만들 때: 아무 빈 폴더에서
#   npm i @gnolang/gno-js-client @gnolang/tm2-js-client esbuild
#   esbuild entry.js --bundle --format=iife --minify --platform=browser --alias:crypto=./crypto-shim.js --outfile=<게임>/web/gnolocal.js.txt
# (게임은 web/gnolocal.js.txt 를 읽어 브라우저에 넣음. Adena 가 없는 브라우저에서만 씀)
