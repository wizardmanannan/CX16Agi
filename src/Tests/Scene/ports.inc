; Sim65 RAM can extend through $9F20. Keep the ports separate from the
; bitmap and the runtime by allocating them in the test program.
.import _ports
VERA_addr_low = _ports
VERA_addr_high = _ports+1
VERA_addr_bank = _ports+2
VERA_data0 = _ports+3
VERA_data1 = _ports+4
VERA_ctrl = _ports+5
VRAM_palette = $1FA00
