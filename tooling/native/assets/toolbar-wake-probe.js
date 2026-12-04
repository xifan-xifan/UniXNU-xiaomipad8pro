(function () {
  var v = document.querySelector('video') || document.querySelector('.bpx-player-video-wrap') || document;
  var t = v.parentElement || v;
  for (var i = 0; i < 3; i++) {
    t.dispatchEvent(new MouseEvent('mousemove', { bubbles: true, clientX: 300, clientY: 200 }));
    v.dispatchEvent(new MouseEvent('mousemove', { bubbles: true, clientX: 300, clientY: 200 }));
  }
  window.__probeState = 'STATE after-a-synthetic-mousemove';
  return 'moved; bar class now=' + (document.querySelector('.bpx-player-toolbar') || { className: '?' }).className.toString().slice(0, 60);
})()
