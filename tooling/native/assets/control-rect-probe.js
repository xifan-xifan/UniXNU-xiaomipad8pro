(function () {
  function cls(e) { return (e.className && e.className.baseVal !== undefined) ? e.className.baseVal : (e.className || '').toString(); }
  function r(e) { var b = e.getBoundingClientRect(); return { x: b.x, y: b.y, w: b.width, h: b.height }; }
  function t(b) { return Math.round(b.x) + ',' + Math.round(b.y) + ',' + Math.round(b.w) + 'x' + Math.round(b.h); }
  var btns = document.querySelectorAll('.bpx-player-ctrl-btn');
  var out = [], band = null;
  for (var i = 0; i < btns.length && i < 16; i++) {
    var s = getComputedStyle(btns[i]), b = r(btns[i]);
    if (b.w < 2 || b.h < 2) continue;
    if (!band) { band = { x: b.x, y: b.y, w: b.w, h: b.h }; }
    else {
      var x2 = Math.max(band.x + band.w, b.x + b.w), y2 = Math.max(band.y + band.h, b.y + b.h);
      band.x = Math.min(band.x, b.x); band.y = Math.min(band.y, b.y); band.w = x2 - band.x; band.h = y2 - band.y;
    }
    out.push('BTN ' + cls(btns[i]).replace('bpx-player-ctrl-btn', '').trim() + ' css=' + t(b) + ' col=' + s.color + ' op=' + s.opacity);
  }
  var CLICK = 'none';
  var v = document.querySelector('video');
  if (v) { var vb = v.getBoundingClientRect(); if (vb.width > 20 && vb.height > 20) {
    CLICK = (Math.round((vb.x + vb.width / 2) / window.innerWidth * 100) / 100) + ',' + (Math.round((vb.y + vb.height / 2) / window.innerHeight * 100) / 100);
  } }
  var bar = document.querySelector('.bpx-player-toolbar') || document.querySelector('[class*=bpx-player-control]');
  return 'BTN ' + btns.length + ' BAND ' + (band ? t(band) : 'none') + ' BARSRC ' + (bar ? cls(bar).slice(0, 34) : '-') +
    ' VIEW ' + window.innerWidth + 'x' + window.innerHeight + ' DPR ' + window.devicePixelRatio +
    ' CLICK ' + CLICK + ' FS ' + !!(document.fullscreenElement || document.webkitFullscreenElement) + ' || ' + out.join(' | ');
})()
