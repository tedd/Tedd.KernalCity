; Kernal City as a 16K cartridge: the packed program is unpacked from the ROM to RAM at $0810 and started.
; Build: mkcart.py writes cartdata.inc (the packed program and cart_end) from ../release/kernalcity.prg.

        .target c64
src     = $fb
dst     = $fd
mp      = $f9

* = $8000
        .word cold                          ; cold start vector
        .word cold                          ; warm start (NMI) vector
        .byte $c3, $c2, $cd, $38, $30       ; "CBM80"
cold:   sei
        cld
        ldx #$ff
        txs
        lda #$2f
        sta $00
        lda #$37
        sta $01
        ; no KERNAL start: the video chip shows nothing until the program sets it
        lda #0
        sta $d011
        sta $d020
        lda #<cartdata
        sta src
        lda #>cartdata
        sta src+1
        lda #<$0810
        sta dst
        lda #>$0810
        sta dst+1
; The format is described in mkcart.py.
unpack: ldy #0
        lda (src),y                         ; the token
        tax
        inc src
        bne +
        inc src+1
+:      txa
        bmi match
        inx                                 ; X + 1 literal bytes
lit:    lda (src),y
        sta (dst),y
        inc src
        bne +
        inc src+1
+:      inc dst
        bne +
        inc dst+1
+:      dex
        bne lit
        beq next
match:  and #$7f
        clc
        adc #3
        tax                                 ; length 3..130
        sec
        lda dst
        sbc (src),y
        sta mp
        iny
        lda dst+1
        sbc (src),y
        sta mp+1
        clc
        lda src
        adc #2
        sta src
        bcc +
        inc src+1
+:      ldy #0
mcopy:  lda (mp),y
        sta (dst),y
        iny
        dex
        bne mcopy
        tya
        clc
        adc dst
        sta dst
        bcc next
        inc dst+1
next:   lda dst
        cmp #<cart_end
        lda dst+1
        sbc #>cart_end
        bcc unpack
        jmp $0810

        .include "cartdata.inc"
