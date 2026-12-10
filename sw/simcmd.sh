# Sourced by the test scripts. run_sim <image> <plusargs>...: an Icarus image (a vvp script) runs under
# vvp -n, a Verilator binary (make SIM=verilator, build/vl/) runs directly. Both take the same plusargs.
run_sim() {
    local sim=$1; shift
    if head -n 1 "$sim" | grep -aq "^#!.*vvp"; then vvp -n "$sim" "$@"; else "$sim" "$@"; fi
}
