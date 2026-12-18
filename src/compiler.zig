
const std = @import("std");

const cvm = @import("charmVM");
const Instruction = cvm.instruction;

pub const MAX_EXPR_LEN = 256;

pub const CompileError = error {};

pub const ResultType = union(enum) {
    int,
};

pub const Code = struct {
    /// the compiled instructions 
    instructions: []Instruction,
    /// the resulting type of the evaluated expression
    result_type: ResultType,
};

// TOKENIZATION ---------------------------------
const TokenTag = enum(u16) {
    ident,
    int_lit,
    float_lit,

    // operators
    assign,
    add,
    sub,
    mul,
    div,

    eof,
};

const Token = struct {
    tag: TokenTag,
    start: u8,
    end: u8,
};

const Lexer = struct {
    src: [MAX_EXPR_LEN]u8,
    pos: u8 = 0,
};

const state = enum {
    start,

    ident,
    int,
    float,

    equal,
    add,
    sub,
    mul,
    div,
};

fn nextToken(l: *Lexer) Token {
    var t: Token = undefined;
    t.start = l.pos;
    
    sw: switch (state.start) {
        .start => switch (l.src[l.pos]) {
            0 => t.tag = .eof,
            ' ', '\t', '\n', '\r' => {
                l.pos += 1;
                continue :sw .start;
            },
            'a'...'z', 'A'...'Z', '_' => {
                
            },
        },
        .ident => {},
        .int => {},
        .float => {},
        .equal => {},
        .add => {},
        .sub => {},
        .mul => {},
        .div => {},
    }

    t.end = l.pos;
    return t;
}
// TOKENIZATION ---------------------------------

/// compile an input expression to charm vm bytecode
pub fn compile(in: [MAX_EXPR_LEN]u8) CompileError![]Instruction {
    var lexer: Lexer = .{ .src = in };
    // TODO :
    // [ ] tokenize raw input
    // [ ] parse token list
    // [ ] validate ast 
    // [ ] check return type
    // [ ] compile into bytecode
    // [ ] return bytecode


    return &.{};
}
