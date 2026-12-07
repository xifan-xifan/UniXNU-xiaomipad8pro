import pathlib
t = pathlib.Path("/private/tmp/mkpaclr128.py").read_text()
t = t.replace("piano-paclr128", "piano-paclr130")
# delay loops also yield to a pending preemption
old = 'while (mach_absolute_time() < piano_deadline) { piano_delay_timer_service(); }'
assert t.count(old) == 2, t.count(old)
t = t.replace(old, 'while (mach_absolute_time() < piano_deadline) { piano_delay_timer_service(); thread_yield_to_preemption(); }')
t = t.replace('cp = "extern void piano_delay_timer_service(void);\\n" + (dst / "clock.c").read_text()',
              'cp = "extern void piano_delay_timer_service(void);\\nextern void thread_yield_to_preemption(void);\\n" + (dst / "clock.c").read_text()', 1)
oldwait = '''\tIOLog("piano: media wait bounded match 30s\\n");
\tmatching->retain();
\tservice = IOService::waitForMatchingService(matching, 30ULL * kSecondScale);
\tIOLog("piano: media wait returned service=%p\\n", service);
'''
assert t.count(oldwait) == 1, t.count(oldwait)
newwait = '''\tIOLog("piano: media wait polling 30s\\n");
\tmatching->retain();
\tservice = NULL;
\tfor (int _i = 0; _i < 3000 && service == NULL; _i++) {
\t\tservice = IOService::getMatchingService(matching);
\t\tif (service == NULL) {
\t\t\tdelay(10);
\t\t}
\t}
\t{
\t\tint _v2 = 0, _e2 = 0;
\t\tpianoRegistryWalk(IORegistryEntry::getRegistryRoot(), 0, &_v2, &_e2);
\t\tIOLog("piano: media walk after wait visited=%d emitted=%d\\n", _v2, _e2);
\t}
\tIOLog("piano: media wait returned service=%p\\n", service);
'''
t = t.replace(oldwait, newwait, 1)
open("/private/tmp/mkpaclr130.py", "w", newline="\n").write(t)
print("wrote mkpaclr130.py")