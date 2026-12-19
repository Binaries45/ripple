
const std = @import("std");

const cvm = @import("charmVM");
const Instruction = cvm.instruction;

pub const MAX_EXPR_LEN = 256;
pub const MAX_TOKENS = MAX_EXPR_LEN / 2 + 1;

pub const CompileError = ParseError;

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
    tag  : TokenTag,
    start: u8,
    end  : u8,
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
    plus,
    minus,
    asterisk,
    slash,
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
            '+' => continue :sw .plus,
            '-' => continue :sw .minus,
            '*' => continue :sw .asterisk,
            '/' => continue :sw .slash,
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
        .plus => {
            l.pos += 1;
            switch (l.src[l.pos]) {
                else => t.tag = .add,
            }
        },
        .minus => {
            l.pos += 1;
            switch (l.src[l.pos]) {
                else => t.tag = .sub,
            }
        },
        .asterisk => {
            l.pos += 1;
            switch (l.src[l.pos]) {
                else => t.tag = .mul,
            }
        },
        .slash => {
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

// PARSING --------------------------------------
const ParseError = error {
    ExpectedExpression,
};

const NodeTag = enum(u16) {
    ident,
    int_lit,
    float_lit,

    assign,
    add,
    sub,
    mul,
    div,
};

const Node = union(NodeTag) {
    // single token nodes
    ident:     u8,
    int_lit:   u8,
    float_lit: u8,

    // binary nodes
    assign: Binary,
    add:    Binary,
    sub:    Binary,
    mul:    Binary,
    div:    Binary,

    const Binary = struct {
        lhs: u8,
        rhs: u8,
    };
};

// comptime { std.debug.assert(@sizeOf(Node) == 4); }

const Ast = struct {
    nodes: [MAX_TOKENS]Node = undefined,
    len: u8 = 0,
};

const Parser = struct {
    ast   : *Ast,
    tokens: [MAX_TOKENS]Token,
    pos   : u8 = 0,

    fn peek(p: *Parser) Token {
        return p.tokens[p.pos];
    }

    fn next(p: *Parser) Token {
        defer p.pos += 1;
        return p.tokens[p.pos];
    }

    fn addNode(p: *Parser, node: Node) u8 {
        const i = p.ast.len;
        p.ast.nodes[i] = node;
        p.ast.len += 1;
        return i;
    }

    fn precedence(t: TokenTag) u8 {
        return switch (t) {
            .assign => 1,
            .add, .sub => 2,
            .mul, .div => 3,
            else => 0,
        };
    }

    fn prefix(p: *Parser) ParseError!u8 {
        const t = p.next();
        
        return switch (t.tag) {
            .ident => p.addNode(.{ .ident = p.pos - 1 }),
            .int_lit => p.addNode(.{ .int_lit = p.pos - 1 }),
            .float_lit => p.addNode(.{ .float_lit = p.pos - 1 }),
            // .add => {},
            // .sub => {},
            else => return error.ExpectedExpression,
        };
    }

    fn parsePrecedence(p: *Parser, min_prec: u8) ParseError!u8 {
        var lhs = try p.prefix();

        while (true) {
            const op = p.peek();
            const prec = precedence(op.tag);
            if (prec < min_prec) break;

            _ = p.next();

            const rhs = try p.parsePrecedence(prec);
            const pl: Node.Binary = .{ 
                .lhs = lhs, 
                .rhs = rhs, 
            };

            lhs = p.addNode(switch (op.tag) {
                .assign => .{ .assign = pl },
                .add => .{ .add = pl },
                .sub => .{ .sub = pl },
                .mul => .{ .mul = pl },
                .div => .{ .div = pl },
                else => unreachable, // TODO : error
            });
        }

        // TODO : postfix

        return lhs;
    }
};

fn parse(tokens: [MAX_TOKENS]Token, ast: *Ast) ParseError!void {
    var p: Parser = .{ 
        .tokens = tokens,
        .ast = ast,
    };
    _ = try p.parsePrecedence(1);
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

    var ast: Ast = .{};
    try parse(tokens, &ast);

    for (ast.nodes[0..ast.len], 0..) |node, idx| {
        std.debug.print("{d:0>3} ", .{idx});
        switch (node) {
            .int_lit => |n| std.debug.print("INT : {s}", .{
                in[tokens[n].start..tokens[n].end]
            }),
            .float_lit => |n| std.debug.print("FLOAT : {s}", .{
                in[tokens[n].start..tokens[n].end]
            }),
            .ident => |n| std.debug.print("IDENT : {s}", .{
                in[tokens[n].start..tokens[n].end]
            }),
            .assign => |n| std.debug.print("ASSIGN : {d} {d}", .{
                n.lhs, n.rhs,
            }),
            .add => |n| std.debug.print("ADD : {d} {d}", .{
                n.lhs, n.rhs,
            }),
            .sub => |n| std.debug.print("SUB : {d} {d}", .{
                n.lhs, n.rhs,
            }),
            .mul => |n| std.debug.print("MUL : {d} {d}", .{
                n.lhs, n.rhs,
            }),
            .div => |n| std.debug.print("DIV : {d} {d}", .{
                n.lhs, n.rhs,
            }),
        }
        std.debug.print("\n", .{});
    }

    // TODO :
    // [ ] parse token list
    // [ ] validate ast 
    // [ ] check return type
    // [ ] compile into bytecode
    // [ ] return bytecode


    return &.{};
}
