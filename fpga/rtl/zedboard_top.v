// ZedBoard top level (Zynq-7020 PL only, no processing system): clock, reset and LEDs around soc.v.
// Build-only column for now (make fmax BOARD=zedboard); the PS + PL block design with the ARM host comes
// with the 2/20 bring-up (docs/nexys-a7.md, "ZedBoard"). Same memory map as the Nexys A7 build, 32 KiB RAM.
//
// Clock: the 100 MHz PL clock GCLK (Y9) goes through an MMCM to CORE_MHZ (default 25 MHz).
// Reset: BTNC (active high), synchronized and held until the MMCM locks.
// Display: the board has 8 LEDs and no 7-segment display. Before the TOHOST store the LEDs show
// LED[6:0] of soc.v; after it LD7 lights and LD6..LD0 show TOHOST[6:0] (0000001 = pass, 0000011 /
// 0000101 = the selftest errors). SW7..SW0 drive the low 8 switch bits of soc.v.
module zedboard_top #(
    parameter INIT_FILE = "",
    parameter CORE_MHZ  = 25,
    parameter MEM_KIB   = 32            // matches sw/c/link.ld
) (
    input  wire       clk,              // GCLK, 100 MHz
    input  wire       btnc,             // reset, active high
    input  wire [7:0] sw,
    output wire [7:0] led
);

    // ------------------------------------------------------------------
    // Clock and reset
    wire clk_core, locked;

    board_clk #(.CORE_MHZ(CORE_MHZ)) u_clk (
        .clk_100m_i (clk),
        .clk_core_o (clk_core),
        .locked_o   (locked)
    );

    reg [1:0] rst_sync = 2'b11;
    always @(posedge clk_core or negedge locked) begin
        if (!locked) rst_sync <= 2'b11;
        else rst_sync <= {rst_sync[0], btnc};
    end
    wire rst = rst_sync[1];

    // ------------------------------------------------------------------
    // Core, memory and I/O
    wire [15:0] led_value;
    wire [31:0] seg_value;
    wire        done;

    soc #(.INIT_FILE(INIT_FILE), .MEM_KIB(MEM_KIB)) u_soc (
        .clk_i       (clk_core),
        .rst_i       (rst),
        .sw_i        ({8'd0, sw}),
        .led_o       (led_value),
        .seg_value_o (seg_value),
        .done_o      (done)
    );

    // ------------------------------------------------------------------
    // Outputs
    assign led = done ? {1'b1, seg_value[6:0]} : {1'b0, led_value[6:0]};

endmodule
