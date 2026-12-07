// SPDX-License-Identifier: LGPL-2.0-or-later

function targetIndex(px, py, currentIdx, n, grid, vertical, isRtl, isBottomToTop) {
    if (n <= 1) {
        return 0;
    }

    // Beyond the major axis, select the actual first or last item, even in
    // multi-row/column layouts or when the final lane is only partly filled.
    const major = vertical ? py : px;
    const extent = vertical ? grid.height : grid.width;
    const reversed = vertical ? isBottomToTop : isRtl;
    if (major <= 0) {
        return reversed ? n - 1 : 0;
    }
    if (major >= extent) {
        return reversed ? 0 : n - 1;
    }

    const lanes = Math.max(1, grid.rowsOrColumns);
    const majorCount = Math.ceil(n / lanes);
    const cw = Math.max(1, grid.cellWidth);
    const ch = Math.max(1, grid.cellHeight);
    const atEdge = px <= 0 || px >= grid.width || py <= 0 || py >= grid.height;
    const cx = Math.max(0, Math.min(grid.width - 0.001, px));
    const cy = Math.max(0, Math.min(grid.height - 0.001, py));
    const effX = isRtl ? grid.width - cx : cx;
    const effY = vertical && isBottomToTop ? grid.height - cy : cy;
    const col = Math.max(0, Math.min((vertical ? lanes : majorCount) - 1, Math.floor(effX / cw)));
    const row = Math.max(0, Math.min((vertical ? majorCount : lanes) - 1, Math.floor(effY / ch)));
    const rawIdx = Math.min(n - 1, vertical ? row * lanes + col : col * lanes + row);
    if (rawIdx === currentIdx || atEdge) {
        return rawIdx;
    }

    const curCol = vertical ? currentIdx % lanes : Math.floor(currentIdx / lanes);
    const curRow = vertical ? Math.floor(currentIdx / lanes) : currentIdx % lanes;
    const inCellX = effX - col * cw;
    const inCellY = effY - row * ch;
    const hx = cw * 0.15;
    const hy = ch * 0.15;
    if ((col > curCol && inCellX < hx)
        || (col < curCol && (cw - inCellX) < hx)
        || (row > curRow && inCellY < hy)
        || (row < curRow && (ch - inCellY) < hy)) {
        return currentIdx;
    }
    return rawIdx;
}
