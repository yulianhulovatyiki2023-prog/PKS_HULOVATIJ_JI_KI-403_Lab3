#!/usr/bin/env bash
# Симуляція UART у GHDL. Складання виконується в ASCII-каталозі (GHDL не підтримує
# кирилицю у шляху до робочої бібліотеки), результати копіюються у sim/.
set -euo pipefail
source "${OSS_CAD:-$HOME/tools/oss-cad-suite}/environment"
HERE="$(cd "$(dirname "$0")" && pwd)"
W="$(mktemp -d /tmp/uart_sim.XXXXXX)"
cp "$HERE"/src/*.vhd "$HERE"/tb/uart_tb.vhd "$W"/
cd "$W"
ghdl -a --std=08 uart_tx.vhd uart_rx.vhd uart_top.vhd uart_tb.vhd
ghdl -e --std=08 uart_tb
ghdl -r --std=08 uart_tb --vcd=uart_tb.vcd 2>&1 | tee sim_log.txt
mkdir -p "$HERE/sim"; cp uart_tb.vcd sim_log.txt "$HERE/sim/"
rm -rf "$W"
