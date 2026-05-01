/**
 * @module AES128Core
 * @brief Full 10-round AES-128 encryption orchestrator
 *
 * Implements complete AES-128 block cipher:
 *   1. Initial round: AddRoundKey only
 *   2. Main rounds 1-9: SubBytes, ShiftRows, MixColumns, AddRoundKey
 *   3. Final round: SubBytes, ShiftRows, AddRoundKey (no MixColumns)
 *
 * Integrates with AESDatapath for per-round computation.
 */

module AES128Core (
    input  logic         clk,
    input  logic         rst_n,
    input  logic [127:0] plaintext,
    input  logic [127:0] key,
    input  logic         valid_in,
    output logic [127:0] ciphertext,
    output logic         valid_out
);

    // ============================================================
    // Round Key Schedule (11 round keys for AES-128)
    // ============================================================
    logic [127:0] round_keys[0:10];

    AES128KeySchedule u_key_schedule (
        .key(key),
        .round_keys(round_keys)
    );

    // ============================================================
    // State Machine for 10 Rounds
    // ============================================================
    typedef enum logic [3:0] {
        IDLE         = 4'h0,
        INITIAL_ARK  = 4'h1,  // Initial AddRoundKey only
        ROUND_1_9    = 4'h2,  // Main rounds 1-9
        FINAL_ROUND  = 4'h3,  // Final round (no MixColumns)
        OUTPUT       = 4'h4
    } state_t;

    state_t state, next_state;
    logic [3:0] round_counter;     // Tracks rounds 1-10

    // ============================================================
    // Datapath Signals
    // ============================================================
    logic [127:0] state_in;
    logic [127:0] state_out;
    logic [127:0] round_key;

    logic datapath_valid_in;
    logic datapath_valid_out;
    logic datapath_use_subbytes;
    logic datapath_use_shiftrows;
    logic datapath_use_mixcolumns;

    // ============================================================
    // AESDatapath Instantiation
    // ============================================================
    AESDatapath u_datapath (
        .clk              (clk),
        .rst_n            (rst_n),
        .valid_in         (datapath_valid_in),
        .state_in         (state_in),
        .round_key        (round_key),
        .state_out        (state_out),
        .valid_out        (datapath_valid_out),
        .use_subbytes     (datapath_use_subbytes),
        .use_shiftrows    (datapath_use_shiftrows),
        .use_mixcolumns   (datapath_use_mixcolumns)
    );

    // ============================================================
    // Ciphertext Register
    // ============================================================
    logic [127:0] ciphertext_reg;

    // ============================================================
    // State Machine Control
    // ============================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            round_counter <= 4'h0;
            ciphertext <= 128'h0;
            valid_out <= 1'b0;
            datapath_valid_in <= 1'b0;
            datapath_use_subbytes <= 1'b0;
            datapath_use_shiftrows <= 1'b0;
            datapath_use_mixcolumns <= 1'b0;
            state_in <= 128'h0;
            round_key <= 128'h0;
        end
        else begin
            state <= next_state;

            // Default outputs
            valid_out <= 1'b0;
            datapath_valid_in <= 1'b0;

            case (state)
                IDLE: begin
                    round_counter <= 4'h0;
                    valid_out <= 1'b0;

                    if (valid_in) begin
                        // Start with initial round: state = plaintext XOR key[0]
                        state_in <= plaintext;
                        round_key <= round_keys[0];
                        datapath_use_subbytes <= 1'b0;   // Skip SB in initial round
                        datapath_use_shiftrows <= 1'b0;  // Skip SR in initial round
                        datapath_use_mixcolumns <= 1'b0; // Skip MC in initial round
                        datapath_valid_in <= 1'b1;
                    end
                end

                INITIAL_ARK: begin
                    // Wait for datapath to complete initial AddRoundKey
                    if (datapath_valid_out) begin
                        round_counter <= 4'h1;
                        state_in <= state_out;
                        round_key <= round_keys[1];
                        datapath_use_subbytes <= 1'b1;
                        datapath_use_shiftrows <= 1'b1;
                        datapath_use_mixcolumns <= 1'b1;
                        datapath_valid_in <= 1'b1;
                    end
                end

                ROUND_1_9: begin
                    // Main rounds with all stages active
                    if (datapath_valid_out) begin
                        if (round_counter == 4'd9) begin
                            // Transition to final round
                            state_in <= state_out;
                            round_key <= round_keys[10];
                            datapath_use_subbytes <= 1'b1;
                            datapath_use_shiftrows <= 1'b1;
                            datapath_use_mixcolumns <= 1'b0;  // No MC in final round
                            datapath_valid_in <= 1'b1;
                            round_counter <= 4'd10;
                        end
                        else begin
                            // Continue with next main round
                            state_in <= state_out;
                            round_key <= round_keys[round_counter + 1];
                            datapath_use_subbytes <= 1'b1;
                            datapath_use_shiftrows <= 1'b1;
                            datapath_use_mixcolumns <= 1'b1;
                            datapath_valid_in <= 1'b1;
                            round_counter <= round_counter + 1;
                        end
                    end
                end

                FINAL_ROUND: begin
                    // Final round (SB + SR + ARK, no MC)
                    if (datapath_valid_out) begin
                        ciphertext <= state_out;
                        valid_out <= 1'b1;
                    end
                end

                default: begin
                    state <= IDLE;
                end
            endcase
        end
    end

    // ============================================================
    // Next State Logic
    // ============================================================
    always_comb begin
        case (state)
            IDLE:
                next_state = valid_in ? INITIAL_ARK : IDLE;
            INITIAL_ARK:
                next_state = datapath_valid_out ? ROUND_1_9 : INITIAL_ARK;
            ROUND_1_9:
                next_state = (datapath_valid_out && round_counter == 4'd9) ? FINAL_ROUND : ROUND_1_9;
            FINAL_ROUND:
                next_state = datapath_valid_out ? IDLE : FINAL_ROUND;
            default:
                next_state = IDLE;
        endcase
    end

endmodule
