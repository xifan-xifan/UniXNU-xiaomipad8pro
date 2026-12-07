from pathlib import Path
src = Path('/private/tmp/mkpaclr123.py')
s = src.read_text()
s = s.replace('/private/tmp/piano-paclr123', '/private/tmp/piano-paclr124')
s = s.replace('piano-ufs123.kc', 'piano-ufs124.kc')
s = s.replace('s123', 's124')
old = '_b = "\\t  uint64_t _ticks = 0;\\n\\t  (void)_ticks;\\n\\t  printf(\\"piano-reset: s124 ticker yields to idle ticks\\\\n\\");\\n\\t  piano_idle_tick_on = 1;\\n\\t  return;\\n\\t  for (;;) {\\n"'
assert s.count(old) == 1, s.count(old)
new = '_b = (\\t  uint64_t _ticks = 0;\\n\\t  (void)_ticks;\\n\\t  printf(\\"piano-reset: s124 ticker blocks for idle ticks\\\\n\\");\\n\\t  piano_idle_tick_on = 1;\\n\\t  assert_wait((event_t)0, THREAD_UNINT);\\n\\t  thread_block(THREAD_CONTINUE_NULL);\\n\\t  for (;;) {\\n")'
s = s.replace(old, new, 1)
with open('/private/tmp/mkpaclr124.py', 'w', newline='') as f:
    f.write(s)
print('wrote 124')