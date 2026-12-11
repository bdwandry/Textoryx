# Phase 59 QA — the print engine, offscreen only

Hard printer-safety rule: the user's default printer is a real device
(Brother MFC-L2740DW). Nothing in this phase's QA may trigger silent
printing, on the port or on the Windows reference. `NPP_QA_PHASE59`
therefore never builds an `NSPrintOperation`: every page renders into a
`CGBitmapContext` (PNG) or `CGPDFContext` (PDF) owned by the scripts here.

## Usage

    ./shoot.sh bands /tmp/p59-bands     # 200-line band document -> bands.pdf + page-NNN.png
    ./shoot.sh ff    /tmp/p59-ff        # form-feed page break     -> ff.pdf + two PNGs
    ./shoot.sh sel   /tmp/p59-sel       # selection clamp swap     -> measurement only
    python3 parity.py bands /tmp/p59-bands /tmp/p59_bands.log
    python3 parity.py ff    /tmp/p59-ff    /tmp/p59_ff.log
    python3 parity.py sel   /tmp/p59-sel   /tmp/p59_sel.log

## What parity.py asserts

* `bands` — the measure/pdf/png page counts agree; `rc`/`rcPage`/`printMarge`
  follow the Printer.cpp formulas (mm margins through `MulDiv`, the band
  insets); the header rule sits at `rc.top - hl/4` and the footer rule at
  `rc.bottom + fl/4` on the pixels; the three header fields and the
  footer-right page number carry ink; the margin strips stay white; the page
  number differs between page 1 and page 2 (the per-page
  `$(CURRENT_PRINTING_PAGE)` substitution).
* `ff` — two pages, page 1 stops at `foundFormFeed - 1`, page 2 resumes at
  `foundFormFeed + 1` (Printer.cpp:422/:434 verbatim).
* `sel` — `startPos 20 > endPos 5` prints the swapped range `[5, 20]`
  (Printer.cpp:204-208).

## Reference capture: documented Tier-skip

The Windows reference's Print dialog offers "Print to file" (PostScript),
but this Mac has no Ghostscript to rasterize it, and driving the reference's
print path through CrossOver is exactly the spool-job hazard this phase
forbids (the stray `Brother_MFC-L2740DW_series-9` job of the recon session).
The 1:1 geometry is therefore pinned numerically instead: the self-tests
assert the reference's own formulas (the `MulDiv` margins, `printMarge`, the
band insets, the FF jump, the selection swap) and parity.py asserts the
pixels those formulas produce. See `docs/PLATFORM_MAPPING.md` Phase 59 for
the device-model mapping.
