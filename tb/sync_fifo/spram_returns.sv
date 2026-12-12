// Exercise a lone spill past the ROB, then bank changes and ROB wrap under stalls.
module spram_case #(
    parameter int unsigned ECC = 0,
    parameter int unsigned PIPE = 0,
    parameter int unsigned FORWARD = 1
) (
    input  logic clk,
    input  logic rst_n,
    input  logic burst,
    output logic done
);
    localparam int WIDTH = (ECC != 0) ? 22 : 16;
    logic [5:0] addr[1:0];
    logic [WIDTH-1:0] din[1:0], dout[1:0], be[1:0];
    logic [1:0] en, we, sb, db, comp, read_banks;
    logic [15:0] payload, result;
    logic wr, rd, accept, offer;
    int unsigned sent, received, cycle, count;

    assign count = burst ? 256 : 17;
    assign payload = 16'h3100 + sent[15:0];
    assign offer = rst_n && sent < count;
    assign accept = rst_n && cycle >= (burst ? 54 : 30)
                    && (!burst || cycle % 7 > 1);
    assign done = received == count;

    fcip_sync_fifo_spram #(
        .ECC_EN(ECC), .SRAM_REQ_PIPE_STAGE(PIPE), .SRAM_RSP_PIPE_STAGE(PIPE),
        .FORWARD_EN(FORWARD)
    ) dut (
        .clk(clk), .rst_n(rst_n), .stall(1'b0), .clear(1'b0),
        .almost_full_threshold_val(7'd120), .almost_empty_threshold_val(7'd1),
        .write_req_vld(offer), .write_req_pld(payload), .write_req_rdy(wr),
        .read_resp_vld(rd), .read_resp_pld(result), .read_resp_rdy(accept),
        .spram_addr(addr), .spram_din(din), .spram_dout(dout), .spram_bit_en(be),
        .spram_en(en), .spram_wren(we),
        .ecc_sb_err(sb), .ecc_db_err(db), .ecc_comp_err(comp),
        .idle(), .empty(), .full(), .almost_empty(), .almost_full()
    );
    for (genvar b=0; b<2; b++) begin : g_bank
        logic [WIDTH-1:0] memory[0:63];
        // REQ/RSP describe the external memory path. PIPE=1 models a
        // registered request and a registered response around a 1T array.
        logic [5:0] a;
        logic [WIDTH-1:0] data, mask, q;
        logic active, write;
        if (PIPE == 1) begin : g_piped
            always_ff @(posedge clk) begin
                active <= en[b] && rst_n;
                write <= we[b];
                a <= addr[b];
                data <= din[b];
                mask <= be[b];
                dout[b] <= q;
            end
        end else begin : g_direct
            assign active = en[b];
            assign write = we[b];
            assign a = addr[b];
            assign data = din[b];
            assign mask = be[b];
            assign dout[b] = q;
        end
        always_ff @(posedge clk) begin
            if (active) begin
                if (write) begin
                    if (mask !== {WIDTH{1'b1}}) $fatal(1, "partial write");
                    memory[a] <= data;
                end else q <= memory[a];
            end
        end
    end
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            sent <= 0;
            received <= 0;
            cycle <= 0;
            read_banks <= 0;
        end else begin
            cycle <= cycle + 1;
            read_banks <= read_banks | (en & ~we);
            if (wr && offer) sent <= sent + 1;
            if (rd && accept) begin
                if (result !== 16'h3100 + received[15:0] || received >= count)
                    $fatal(1, "ECC=%0d PIPE=%0d FW=%0d item=%0d data=%h",
                           ECC, PIPE, FORWARD, received, result);
                received <= received + 1;
            end
            if (!$onehot0(dut.mem_rsp_en) || |{sb,db,comp})
                $fatal(1, "unexpected response or ECC event");
            if (done && (sent != count || read_banks == 0 || (burst && read_banks != 3)))
                $fatal(1, "incomplete traffic or SRAM coverage");
            if (cycle == 1600 && !done)
                $fatal(1, "stalled ECC=%0d PIPE=%0d sent=%0d received=%0d", ECC, PIPE, sent, received);
        end
    end
endmodule

module spram_returns(input logic clk, rst_n, burst, output logic complete);
    logic [3:0] done;
    spram_case #(.ECC(0)) plain (clk, rst_n, burst, done[0]);
    spram_case #(.ECC(1)) ecc (clk, rst_n, burst, done[1]);
    spram_case #(.ECC(1), .PIPE(1)) piped (clk, rst_n, burst, done[2]);
    spram_case #(.ECC(1), .FORWARD(0)) buffered (clk, rst_n, burst, done[3]);
    assign complete = &done;
endmodule
