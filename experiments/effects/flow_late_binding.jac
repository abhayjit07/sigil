# Probe: Jac `flow` binds the variables of its expression late (when the pool
# thread starts). The comprehension form passed here by luck; the for-loop form
# ran the LAST function five times. Run: jac run --no-serve flow_late_binding.jac

import time;
glob seen: list[str] = [];
def mk(tag: str) -> any {
    def f() { time.sleep(0.05); seen.append(tag); }
    return f;
}
with entry {
    fns = [mk("a"), mk("b"), mk("c"), mk("d"), mk("e")];
    futs = [flow _fn() for _fn in fns];
    for x in futs { wait x; }
    print("comprehension:", sorted(seen));
    seen.clear();
    futs2: list[any] = [];
    for _g in fns { futs2.append(flow _g()); }
    for x in futs2 { wait x; }
    print("for-loop:", sorted(seen));
}
