`timescale 1ns/1ps

module program_counter (
    input  logic clk, rst, pc_src,
    input  logic [31:0] imm_ext,
    output logic [31:0] pc
);
    always_ff @(posedge clk or posedge rst) begin
        if (rst)
            pc <= 32'd0;
        else if (pc_src)
            pc <= pc + imm_ext;
        else
            pc <= pc + 32'd4;
    end
endmodule

module instruction_memory (
    input  logic [31:0] addr,
    output logic [31:0] instruction
);
    logic [31:0] rom [0:255];

    initial begin
        for (int i = 0; i < 256; i++)
            rom[i] = 32'h00000013;
        $readmemh("program.mem", rom);
    end

    assign instruction = rom[addr[9:2]];
endmodule

module register_file (
    input  logic clk, rst, reg_write,
    input  logic [4:0] a1, a2, a3,
    input  logic [31:0] wd3,
    output logic [31:0] rd1, rd2
);
    logic [31:0] regs [0:31];

    assign rd1 = (a1 == 5'd0) ? 32'd0 : regs[a1];
    assign rd2 = (a2 == 5'd0) ? 32'd0 : regs[a2];

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            for (int i = 0; i < 32; i++)
                regs[i] <= 32'd0;
        end else if (reg_write && a3 != 5'd0) begin
            regs[a3] <= wd3;
        end
    end
endmodule

module imm_gen (
    input  logic [31:0] instr,
    output logic [31:0] imm_ext
);
    logic [6:0] opcode;
    logic [31:0] imm_i, imm_s, imm_b;

    assign opcode = instr[6:0];
    assign imm_i = {{20{instr[31]}}, instr[31:20]};
    assign imm_s = {{20{instr[31]}}, instr[31:25], instr[11:7]};
    assign imm_b = {{19{instr[31]}}, instr[31], instr[7],
                    instr[30:25], instr[11:8], 1'b0};

    always_comb begin
        case (opcode)
            7'b0010011, 7'b0000011: imm_ext = imm_i;
            7'b0100011: imm_ext = imm_s;
            7'b1100011: imm_ext = imm_b;
            default: imm_ext = 32'd0;
        endcase
    end
endmodule

module control_unit (
    input  logic [6:0] opcode,
    input  logic [2:0] funct3,
    input  logic funct7_5,
    output logic reg_write, alu_src, mem_read, mem_write, result_src, branch,
    output logic [2:0] alu_control
);
    always_comb begin
        reg_write = 1'b0;
        alu_src = 1'b0;
        mem_read = 1'b0;
        mem_write = 1'b0;
        result_src = 1'b0;
        branch = 1'b0;
        alu_control = 3'b000;

        case (opcode)
            7'b0110011: begin
                case ({funct7_5, funct3})
                    4'b0000: reg_write = 1'b1;
                    4'b1000: begin
                        reg_write = 1'b1;
                        alu_control = 3'b001;
                    end
                    4'b0111: begin
                        reg_write = 1'b1;
                        alu_control = 3'b010;
                    end
                    4'b0110: begin
                        reg_write = 1'b1;
                        alu_control = 3'b011;
                    end
                    default: begin end
                endcase
            end
            7'b0010011: begin
                if (funct3 == 3'b000) begin
                    reg_write = 1'b1;
                    alu_src = 1'b1;
                end
            end
            7'b0000011: begin
                if (funct3 == 3'b010) begin
                    reg_write = 1'b1;
                    alu_src = 1'b1;
                    mem_read = 1'b1;
                    result_src = 1'b1;
                end
            end
            7'b0100011: begin
                if (funct3 == 3'b010) begin
                    alu_src = 1'b1;
                    mem_write = 1'b1;
                end
            end
            7'b1100011: begin
                if (funct3 == 3'b000) begin
                    branch = 1'b1;
                    alu_control = 3'b001;
                end
            end
            default: begin end
        endcase
    end
endmodule

module alu_32bit (
    input  logic [31:0] a, b,
    input  logic [2:0] alu_control,
    output logic [31:0] result,
    output logic zero
);
    always_comb begin
        case (alu_control)
            3'b000: result = a + b;
            3'b001: result = a - b;
            3'b010: result = a & b;
            3'b011: result = a | b;
            default: result = 32'd0;
        endcase
    end

    assign zero = (result == 32'd0);
endmodule

module data_memory (
    input  logic clk, mem_read, mem_write,
    input  logic [31:0] addr, wd,
    output logic [31:0] rd
);
    logic [31:0] ram [0:255];

    assign rd = mem_read ? ram[addr[9:2]] : 32'd0;

    always_ff @(posedge clk) begin
        if (mem_write)
            ram[addr[9:2]] <= wd;
    end
endmodule

module riscv_single_cycle (
    input logic clk, rst
);
    logic [31:0] pc, instruction, imm_ext;
    logic [31:0] rd1, rd2, alu_b, alu_result, mem_data, write_data;
    logic reg_write, alu_src, mem_read, mem_write, result_src, branch;
    logic zero, pc_src;
    logic [2:0] alu_control;

    assign pc_src = branch & zero;
    assign alu_b = alu_src ? imm_ext : rd2;
    assign write_data = result_src ? mem_data : alu_result;

    program_counter pc_unit (
        .clk(clk), .rst(rst), .pc_src(pc_src), .imm_ext(imm_ext), .pc(pc)
    );

    instruction_memory imem (
        .addr(pc), .instruction(instruction)
    );

    register_file rf (
        .clk(clk), .rst(rst), .reg_write(reg_write),
        .a1(instruction[19:15]), .a2(instruction[24:20]), .a3(instruction[11:7]),
        .wd3(write_data), .rd1(rd1), .rd2(rd2)
    );

    imm_gen immediate (
        .instr(instruction), .imm_ext(imm_ext)
    );

    control_unit control (
        .opcode(instruction[6:0]), .funct3(instruction[14:12]), .funct7_5(instruction[30]),
        .reg_write(reg_write), .alu_src(alu_src), .mem_read(mem_read),
        .mem_write(mem_write), .result_src(result_src), .branch(branch),
        .alu_control(alu_control)
    );

    alu_32bit alu (
        .a(rd1), .b(alu_b), .alu_control(alu_control), .result(alu_result), .zero(zero)
    );

    data_memory dmem (
        .clk(clk), .mem_read(mem_read), .mem_write(mem_write & ~rst),
        .addr(alu_result), .wd(rd2), .rd(mem_data)
    );
endmodule
