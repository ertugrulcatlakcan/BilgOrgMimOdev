`timescale 1ns/1ps

module testbench;
    logic clk = 1'b0;
    logic rst = 1'b0;

    riscv_single_cycle dut (.clk(clk), .rst(rst));

    always #5 clk = ~clk;

    task automatic check_value(
        input string name,
        input logic [31:0] actual, expected
    );
        if (actual !== expected)
            $fatal(1, "%0t %s: expected 0x%08h, got 0x%08h",
                   $time, name, expected, actual);
    endtask

    task automatic check_reg(
        input int index,
        input logic [31:0] expected
    );
        check_value($sformatf("x%0d", index), dut.rf.regs[index], expected);
    endtask

    task automatic step(input logic [31:0] next_pc);
        @(posedge clk);
        $display("PC=%02h instr=%08h ALU=%08h WE=%b MR=%b MW=%b branch=%b taken=%b",
                 dut.pc, dut.instruction, dut.alu_result, dut.reg_write,
                 dut.mem_read, dut.mem_write, dut.branch, dut.pc_src);
        #1;
        check_value("next PC", dut.pc, next_pc);
    endtask

    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, testbench);

        #1 rst = 1'b1;
        #1 check_value("asynchronous reset PC", dut.pc, 32'd0);
        @(negedge clk);
        rst = 1'b0;

        step(32'd4);
        check_reg(1, 32'd10);
        step(32'd8);
        check_reg(2, 32'd6);
        step(32'd12);
        check_reg(3, 32'd16);
        step(32'd16);
        check_reg(4, 32'd4);
        step(32'd20);
        check_value("RAM at byte address 4", dut.dmem.ram[1], 32'd16);
        step(32'd24);
        check_reg(5, 32'd16);
        step(32'd32);
        check_reg(6, 32'd0);
        step(32'd36);
        check_reg(6, 32'd0);
        check_reg(7, 32'd20);
        check_reg(0, 32'd0);
        $display("PASS: PDF program");

        rst = 1'b1;
        #1;
        check_value("asynchronous reset PC", dut.pc, 32'd0);
        dut.imem.rom[0]  = 32'h07B00013;
        dut.imem.rom[1]  = 32'hFFF00093;
        dut.imem.rom[2]  = 32'h0010F133;
        dut.imem.rom[3]  = 32'h002061B3;
        dut.imem.rom[4]  = 32'h00008463;
        dut.imem.rom[5]  = 32'h00800213;
        dut.imem.rom[6]  = 32'hFE322E23;
        dut.imem.rom[7]  = 32'hFFC22283;
        dut.imem.rom[8]  = 32'h00100313;
        dut.imem.rom[9]  = 32'hFFF30313;
        dut.imem.rom[10] = 32'hFE030EE3;
        @(negedge clk);
        rst = 1'b0;

        step(32'd4);
        check_reg(0, 32'd0);
        step(32'd8);
        check_reg(1, 32'hFFFFFFFF);
        step(32'd12);
        check_reg(2, 32'hFFFFFFFF);
        step(32'd16);
        check_reg(3, 32'hFFFFFFFF);
        step(32'd20);
        step(32'd24);
        check_reg(4, 32'd8);
        step(32'd28);
        check_value("RAM with negative store offset", dut.dmem.ram[1], 32'hFFFFFFFF);
        step(32'd32);
        check_reg(5, 32'hFFFFFFFF);
        step(32'd36);
        check_reg(6, 32'd1);
        step(32'd40);
        check_reg(6, 32'd0);
        step(32'd36);
        $display("PASS: x0, and, or, signed offsets and both branch outcomes");
        $finish;
    end
endmodule
