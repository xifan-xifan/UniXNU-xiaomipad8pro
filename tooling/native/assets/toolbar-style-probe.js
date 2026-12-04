(function () {
  function px(v) { return Math.round(parseFloat(v) || 0); }
  function dump(e, label) {
    var s = getComputedStyle(e), r = e.getBoundingClientRect();
    var cls = (e.className && e.className.baseVal !== undefined) ? e.className.baseVal : (e.className || '').toString();
    return label + ' ' + e.tagName + '.' + cls.slice(0, 52) + ' op=' + s.opacity + ' vis=' + s.visibility + ' disp=' + s.display
      + ' col=' + s.color + ' fill=' + (s.fill || '-') + ' bg=' + s.backgroundColor + ' bf=' + s.backdropFilter
      + ' shadow=' + (s.textShadow || s.boxShadow || '-').slice(0, 26) + ' rect=' + px(r.x) + ',' + px(r.y) + ' ' + px(r.width) + 'x' + px(r.height);
  }
  var sel = '[class*=bpx-player-ctrl],[class*=bpx-player-toolbar],[class*=bpx-player-controller],[class*=bpx-player-control-mask],[class*=bpx-player-icon]';
  var set = document.querySelectorAll(sel), out = [], seen = {};
  for (var i = 0; i < set.length && out.length < 14; i++) {
    var e = set[i], r = e.getBoundingClientRect();
    var cls = ((e.className && e.className.baseVal !== undefined) ? e.className.baseVal : (e.className || '').toString());
    var key = cls.slice(0, 30);
    if (seen[key]) continue;
    if (r.width < 4 && r.height < 4 && !/ctrl/.test(cls)) continue;
    seen[key] = 1;
    out.push(dump(e, 'C' + out.length));
  }
  var cont = document.querySelector('.bpx-player-container');
  return 'N ' + set.length + ' CONT ' + (cont ? getComputedStyle(cont).cursor + ' ' + Math.round(cont.getBoundingClientRect().width) + 'x' + Math.round(cont.getBoundingClientRect().height) : 'none') + ' :: ' + out.join(' || ');
})()
