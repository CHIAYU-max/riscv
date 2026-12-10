"""Command line for a compiled testbench: an Icarus image (a vvp script, first line "#! .../vvp") runs under
vvp -n; a Verilator binary (make SIM=verilator, build/vl/) runs directly. Both take the same plusargs."""


def sim_cmd(sim):
    with open(sim, "rb") as f:
        first = f.readline(200)
    return ["vvp", "-n", sim] if first.startswith(b"#!") and b"vvp" in first else [sim]
