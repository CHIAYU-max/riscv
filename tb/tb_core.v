`timescale 1ns / 1ps
// Testbench for rv32i_core (SystemVerilog strings; compile with iverilog -g2012): runs one program and reports PASS / FAIL / TIMEOUT.
//
//   vvp build/sim_core +HEX=build/tests/add.hex +NAME=add [+VCD] [+MAX_CYCLES=n]
//
// Memory: 64 KiB RAM at 0x0000_0000 holding code and data (loaded from +HEX, one
// 32-bit word per line). Instruction and data ports read the same array
// asynchronously, so self-modifying code is visible to instruction fetch.
// A store to TOHOST (0x8000_0000) ends the run: 1 = pass, (n << 1) | 1 = fail in test n.
// A store to PUTC (0x8000_0010) adds the character in bits [7:0] to the output; each line is printed as
// "OUT <name>: <text>" (sim_puts in sw/c/mmio.h).
// See README.md ("Core interface") for the port contract.
//
// +TRACE=<file> writes every store (S lines) for sw/trace_diff.py. Built with
// -DRETIRE_TRACE, the core's optional retire_* ports are connected too and every
// retired instruction is written (R lines); see README.md ("Golden model and trace comparison").
module tb_core;

    localparam MEM_WORDS = 16384;  // 64 KiB
    localparam AW        = 14;     // word address bits
    localparam TOHOST    = 32'h8000_0000;
    localparam PUTC      = 32'h8000_0010;

    reg clk = 1'b0;
    reg rst = 1'b1;
    // half clock period in ns; the post-layout simulation (asic/run_asic.sh) sets it to half the target cycle
`ifndef TB_HALF_PERIOD
`define TB_HALF_PERIOD 5
`endif
    always #(`TB_HALF_PERIOD) clk = ~clk;

    reg [31:0] mem [0:MEM_WORDS-1];

    wire [31:0] imem_addr;
    wire [31:0] imem_rdata;
    wire [31:0] dmem_addr;
    wire [31:0] dmem_wdata;
    wire [3:0]  dmem_wstrb;
    wire [31:0] dmem_rdata;
`ifdef RETIRE_TRACE
    wire        retire_valid;
    wire [31:0] retire_pc;
    wire [31:0] retire_insn;
    wire [4:0]  retire_rd;
    wire [31:0] retire_rd_wdata;
`endif

    rv32i_core dut (
        .clk        (clk),
        .rst        (rst),
        .imem_addr  (imem_addr),
        .imem_rdata (imem_rdata),
        .dmem_addr  (dmem_addr),
        .dmem_wdata (dmem_wdata),
        .dmem_wstrb (dmem_wstrb),
`ifdef RETIRE_TRACE
        .retire_valid    (retire_valid),
        .retire_pc       (retire_pc),
        .retire_insn     (retire_insn),
        .retire_rd       (retire_rd),
        .retire_rd_wdata (retire_rd_wdata),
`endif
        .dmem_rdata (dmem_rdata)
    );

    wire imem_in_ram = (imem_addr >> (AW + 2)) == 0;
    wire dmem_in_ram = (dmem_addr >> (AW + 2)) == 0;

    assign imem_rdata = imem_in_ram ? mem[imem_addr[AW+1:2]] : 32'h0000_0000;
    assign dmem_rdata = dmem_in_ram ? mem[dmem_addr[AW+1:2]] : 32'h0000_0000;

    string  name;
    string  hex;
    string  trace_path;
    integer trace_fd = 0;
    integer max_cycles;
    integer cycles;
    integer i;
    string  text_line = "";

    // PUTC: collect characters, print a line at each newline
    task put_char(input [7:0] c);
        begin
            if (c == 8'h0A) begin
                $display("OUT     %0s: %0s", name, text_line);
                text_line = "";
            end else begin
                text_line = {text_line, string'(c)};
            end
        end
    endtask

    task finish_with(input string result, input integer detail);
        begin
            if (text_line.len() > 0) $display("OUT     %0s: %0s", name, text_line);
            if (result == "PASS")
                $display("PASS    %0s (%0d cycles)", name, cycles);
            else if (result == "FAIL")
                $display("FAIL    %0s: test case %0d (%0d cycles)", name, detail, cycles);
            else
                $display("%0s %0s: pc 0x%08h (%0d cycles)", result, name, imem_addr, cycles);
            if (trace_fd) $fclose(trace_fd);
            $finish;
        end
    endtask

    initial begin
        if (!$value$plusargs("NAME=%s", name)) name = "program";
        if (!$value$plusargs("MAX_CYCLES=%d", max_cycles)) max_cycles = 100000;
        if (!$value$plusargs("HEX=%s", hex)) begin
            $display("ERROR   no program: pass +HEX=<file>");
            $finish;
        end
        for (i = 0; i < MEM_WORDS; i = i + 1) mem[i] = 32'h0000_0000;
        $readmemh(hex, mem);
        if ($value$plusargs("TRACE=%s", trace_path)) trace_fd = $fopen(trace_path, "w");
        if ($test$plusargs("VCD")) begin
            $dumpfile({"build/", name, ".vcd"});
            $dumpvars(0, tb_core);
        end
        cycles = 0;
        // Release reset at the falling edge after the 5th rising edge: the core first sees rst = 0 at the 6th
        // rising edge, as with a nonblocking release at the 5th, but without a race in Verilator (which runs
        // a nonblocking assignment in an initial block as a blocking one)
        repeat (5) @(posedge clk);
        @(negedge clk) rst = 1'b0;
    end

    always @(posedge clk) begin
        if (!rst) begin
            cycles <= cycles + 1;
            if (cycles >= max_cycles)
                finish_with("TIMEOUT", 0);
`ifdef RETIRE_TRACE
            if (trace_fd && retire_valid)
                $fdisplay(trace_fd, "R pc=%08h insn=%08h rd=%02d val=%08h", retire_pc, retire_insn,
                          retire_rd, retire_rd == 5'd0 ? 32'd0 : retire_rd_wdata);
`endif
            if (|dmem_wstrb) begin
                if (trace_fd)
                    $fdisplay(trace_fd, "S addr=%08h data=%08h strb=%01h", dmem_addr, dmem_wdata, dmem_wstrb);
                if (dmem_addr == TOHOST) begin
                    if (dmem_wdata == 32'd1)
                        finish_with("PASS", 0);
                    else
                        finish_with("FAIL", dmem_wdata >> 1);
                end else if (dmem_addr == PUTC) begin
                    if (dmem_wstrb[0]) put_char(dmem_wdata[7:0]);
                end else if (dmem_in_ram) begin
                    if (dmem_wstrb[0]) mem[dmem_addr[AW+1:2]][7:0]   <= dmem_wdata[7:0];
                    if (dmem_wstrb[1]) mem[dmem_addr[AW+1:2]][15:8]  <= dmem_wdata[15:8];
                    if (dmem_wstrb[2]) mem[dmem_addr[AW+1:2]][23:16] <= dmem_wdata[23:16];
                    if (dmem_wstrb[3]) mem[dmem_addr[AW+1:2]][31:24] <= dmem_wdata[31:24];
                end else if (dmem_addr[31]) begin
                    // Other I/O registers (LED, SEG on the board): just log the write
                    $display("MMIO    %0s: [0x%08h] <= 0x%08h", name, dmem_addr, dmem_wdata);
                end else begin
                    $display("ERROR   %0s: store to unmapped address 0x%08h", name, dmem_addr);
                    finish_with("BADADDR", 0);
                end
            end
        end
    end

endmodule
