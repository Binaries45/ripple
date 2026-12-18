
const std = @import("std");

const cvm = @import("charmVM");
const Instruction = cvm.instruction;

pub const MAX_EXPR_LEN = 256;
pub const MAX_TOKENS = MAX_EXPR_LEN / 2 + 1;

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

    invalid,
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
    invalid,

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
                t.start = l.pos;
                continue :sw .start;
            },
            'a'...'z', 'A'...'Z', '_' => {
                l.pos += 1;
                continue :sw .ident;
            },
            '0'...'9' => {
                l.pos += 1;
                continue :sw .int;
            },
            '.' => {
                l.pos += 1;
                continue :sw .float;
            },
            '=' => continue :sw .equal,
            '+' => continue :sw .add,
            '-' => continue :sw .sub,
            '*' => continue :sw .mul,
            '/' => continue :sw .div,
            else => {
                l.pos += 1;
                continue :sw .invalid;
            }
        },
        .invalid => {
            t.tag = .invalid;
            switch (l.src[l.pos]) {
                0, ' ', '\t', '\n', '\r' => {},
                else => {
                    l.pos += 1;
                    continue :sw .invalid;
                },
            }
        },
        .ident => {
            switch (l.src[l.pos]) {
                'a'...'z', 'A'...'Z', '0'...'9', '_' => {
                    l.pos += 1;
                    continue :sw .ident;
                },
                else => t.tag = .ident,
            }
        },
        .int => {
            switch (l.src[l.pos]) {
                '0'...'9' => {
                    l.pos += 1;
                    continue :sw .int;
                },
                '.' => {
                    l.pos += 1;
                    continue :sw .float;
                },
                else => t.tag = .int_lit,
            }
        },
        .float => {
            switch (l.src[l.pos]) {
                '0'...'9' => {
                    l.pos += 1;
                    continue :sw .float;
                },
                // TODO : scientific notation (3e9)
                else => t.tag = .float_lit,
            }
        },
        .equal => {
            l.pos += 1;
            switch (l.src[l.pos]) {
                else => t.tag = .assign,
            }
        },
        .add => {
            l.pos += 1;
            switch (l.src[l.pos]) {
                else => t.tag = .add,
            }
        },
        .sub => {
            l.pos += 1;
            switch (l.src[l.pos]) {
                else => t.tag = .sub,
            }
        },
        .mul => {
            l.pos += 1;
            switch (l.src[l.pos]) {
                else => t.tag = .mul,
            }
        },
        .div => {
            l.pos += 1;
            switch (l.src[l.pos]) {
                else => t.tag = .div,
            }
        },
    }

    t.end = l.pos;
    return t;
}
//-----------------------------------------------

/// compile an input expression to charm vm bytecode
pub fn compile(in: [MAX_EXPR_LEN]u8) CompileError![]Instruction {
    var lexer: Lexer = .{ .src = in };
    var tokens: [MAX_TOKENS]Token = @splat(Token {
        .tag   = .eof,
        .start = 255,
        .end   = 255,
    });

    var i: u8 = 0;
    while (true) : (i += 1) {
        tokens[i] = nextToken(&lexer);
        if (tokens[i].tag == .eof) break;
    }

    for (tokens) |t| {
        std.debug.print("{s: <12} : '{s}'\n", .{
            @tagName(t.tag), in[t.start..t.end]
        });
    }
    // TODO :
    // [ ] parse token list
    // [ ] validate ast 
    // [ ] check return type
    // [ ] compile into bytecode
    // [ ] return bytecode


    return &.{};
}
