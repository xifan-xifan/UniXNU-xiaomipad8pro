(function () {
  var out = [], seen = 0, all = document.querySelectorAll('*');
  var want = /btn|control|toolbar|setting|fullscreen|volume|width|icon/;
  for (var i = 0; i < all.length && seen < 16; i++) {
    var e = all[i];
    var c = (e.className && e.className.toString) ? e.className.toString() : '';
    if (!want.test(c)) continue;
    var r = e.getBoundingClientRect();
    if (r.width < 4 || r.height < 4) continue;
    var s = getComputedStyle(e);
    out.push(e.tagName + '.' + c.slice(0, 26)
      + ' op=' + s.opacity + ' vis=' + s.visibility + ' disp=' + s.display
      + ' col=' + s.color + ' bf=' + s.backdropFilter + ' mask=' + (s.maskImage || s.webkitMaskImage || 'none').slice(0, 22)
      + ' blend=' + s.mixBlendMode + ' filter=' + s.filter.slice(0, 22)
      + ' bg=' + s.backgroundColor + ' rect=' + Math.round(r.x) + ',' + Math.round(r.y) + ' ' + Math.round(r.width) + 'x' + Math.round(r.height));
    seen++;
  }
  var v = document.querySelector('video');
  return 'URL ' + location.href + ' TITLE ' + document.title + ' VIDEO ' + (v ? Math.round(v.getBoundingClientRect().width) + 'x' + Math.round(v.getBoundingClientRect().height) : 'none')
    + ' DPR ' + window.devicePixelRatio + ' N ' + out.length + ' :: ' + out.join(' || ');
})()
