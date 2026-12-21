
const std = @import("std");
const ArrayList = std.ArrayList;

const cvm = @import("charmVM");
const inst = cvm.instruction;
const Instruction = inst.Instruction;
const Op = inst.Op;
const Payload = inst.Payload;

const Context = @import("Context.zig");

pub const MAX_EXPR_LEN = 256;
pub const MAX_TOKENS = MAX_EXPR_LEN / 2 + 1;

pub const CompileError = ParseError 
                         || SemanticError 
                         || CodegenError;

pub const Type = enum {
    /// the resulting value is an integer
    int,
    /// the resulting value is a floating point number 
    float,
    /// the operation performed produced no value 
    /// and is likely storing one instead
    void,
};

pub const Code = struct {
    /// the compiled instructions 
    instructions: []Instruction,
    /// the resulting type of the evaluated expression
    result_type: Type,
};

/// compile an input expression to charm vm bytecode
pub fn compile(in: [MAX_EXPR_LEN]u8, ctx: *Context) CompileError!Code {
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

    const sema: Sema = .{
        .raw = in,
        .tokens = tokens,
        .ast = &ast,
    };

    const rt = try analyse(&sema, ctx);
    // TODO : the memory from here is on the stack and might not work
    //        properly when ran in the vm, make sure that this memory
    //        isnt overwritten or freed before the vm is done running
    const instructions = try codegen(&sema, ctx);

    return .{
        .instructions = instructions,
        .result_type = rt,
    };
}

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
    root: u8 = 0,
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

            const rhs = try p.parsePrecedence(
                prec + if (op.tag == .assign) @as(u8, 0) else @as(u8, 1)
            );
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
                else => unreachable, // TODO : possibly error if needed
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
    ast.root = try p.parsePrecedence(1);
    // TODO : error for trailing tokens that are not used
}
//-----------------------------------------------

// SEMA -----------------------------------------
const SemanticError = error {
    TypeMismatch,
    UndefinedVariable,
    InvalidAssignment,
    OutOfMemory,
};

const Sema = struct {
    raw   : [MAX_EXPR_LEN]u8,
    tokens: [MAX_TOKENS]Token,
    ast   : *const Ast,

    fn lexeme(s: *const Sema, t: u8) []const u8 {
        const token = s.tokens[t];    
        return s.raw[token.start..token.end];
    }
};

// TODO : semantic and parsing errors will need to be handled far better,
// perhaps we return a result type with some error payload that can be
// more helpful (like the span causing the error).
fn exprType(s: *const Sema, ctx: *Context, idx: u8) SemanticError!Type {
    switch (s.ast.nodes[idx]) {
        .ident => |t| {
            const variable = ctx.get(s.lexeme(t));
            if (variable) |v| return v.ty;
            return error.UndefinedVariable;
        },
        .int_lit => return .int,
        .float_lit => return .float,
        .add, .sub, .mul, .div => |b| {
            const l = try exprType(s, ctx, b.lhs); 
            const r = try exprType(s, ctx, b.rhs); 
            // TODO : type coercion (int -> float implicitly)
            //        this can then be handled by simply generating
            //        some extra isntructions
            if (l != r) return error.TypeMismatch;
            return l;
        },
        .assign => |b| {
            const name = switch (s.ast.nodes[b.lhs]) {
                .ident => |t| s.lexeme(t),
                else => return error.InvalidAssignment,
            };

            const r = try exprType(s, ctx, b.rhs);

            if (ctx.get(name)) |v| {
                if (v.ty != r) return error.TypeMismatch;
            } else {
                _ = try ctx.declare(name, r);
            }
            return .void;
        },
    }
}

fn analyse(s: *const Sema, ctx: *Context) SemanticError!Type {
    // TODO : codegen errors will result in variable with types but
    // no values, maybe defer actually storing the variables until
    // codegen succeeds.
    return exprType(s, ctx, s.ast.root);
}
//-----------------------------------------------

// codegen --------------------------------------
const CodegenError = error {
    NoMoreRegisters,
    IntLiteralTooLarge,
    UndefinedVariable,
    OutOfMemory,
};

// context for codegen
const CG = struct {
    s   : *const Sema,
    ctx : *Context,
    out : ArrayList(Instruction) = .empty,
    next: u8 = 1,

    fn alloc(cg: *CG) CodegenError!u5 {
        if (cg.next > std.math.maxInt(u5)) return error.NoMoreRegisters;
        defer cg.next += 1;
        return @intCast(cg.next);
    }

    fn free(cg: *CG, r: u5) void {
        std.debug.assert(@as(u8, r) + 1 == cg.next);
        cg.next -= 1;
    }

    fn emit(cg: *CG, op: Op, pl: Payload) !void {
        try cg.out.append(cg.ctx.gpa, .{
            .op = op,
            .pl = pl,
        });
    }

    fn emitR(cg: *CG, op: Op, ra: u5, rb: u5, rd: u5) !void {
        try cg.emit(op, .{ .register = .{
            .imm = 0,
            .ra = ra,
            .rb = rb,
            .rd = rd,
            .size = 1,
        }});
    }
    
    fn emitI(cg: *CG, op: Op, ra: u5, rd: u5, imm: u14) !void {
        try cg.emit(op, .{ .immediate = .{
            .ra = ra,
            .rd = rd,
            .imm = imm,
        }});
    }
    
    fn emitS(cg: *CG, op: Op, ra: u5, rb: u5, imm: u14) !void {
        try cg.emit(op, .{ .store = .{
            .ra = ra,
            .rb = rb,
            .imm = imm,
        }});
    }
    
    fn emitB(cg: *CG, op: Op, ra: u5, rb: u5, imm: u14) !void {
        try cg.emit(op, .{ .branch = .{
            .ra = ra,
            .rb = rb,
            .imm = imm,
        }});
    }
    
    fn emitJ(cg: *CG, op: Op, rd: u5, imm: i19) !void {
        try cg.emit(op, .{ .jump = .{
            .imm = imm,
            .rd = rd,
        }});
    }
    
    fn emitU(cg: *CG, op: Op, rd: u5, imm: u18) !void {
        try cg.emit(op, .{ .upper = .{
            .imm = imm,
            .rd = rd,
        }});
    }

    /// emit a load instruction specifically for variables, 
    /// this loads a full word from the stack with no offset register
    fn emitLoad(cg: *CG, rd: u5, addr: u14) !void {
        try cg.emitI(.lw, 0, rd, addr);
    }

    /// emit a store instruction for a variable,
    /// this stores a full word on the stack with no offset register
    fn emitStore(cg: *CG, src: u5, addr: u14) !void {
        try cg.emitS(.sw, 0, src, addr);
    }

    /// load a 64 bit const 
    fn emitLiteral(cg: *CG, rd: u5, v: u64) !void {
        // small immediate
        if (v < std.math.maxInt(u14)) {
            return cg.emitI(.lsi, 0, rd, @intCast(v));
        }

        // 32 bit immediate
        if (v < std.math.maxInt(u32)) {
            try cg.emitU(.lui, rd, @intCast(v >> 14));
            const low: u14 = @truncate(v);
            if (low != 0) {
                const tmp = try cg.alloc();
                defer cg.free(tmp);

                try cg.emitI(.lsi, 0, rd, low);
                try cg.emitR(.add, rd, tmp, rd);
            }
            return;
        }

        @panic("64 bit literals not yet supported");
    }

    fn gen(cg: *CG, node: u8) CodegenError!?u5 {
        switch (cg.s.ast.nodes[node]) {
            .int_lit => |t| {
                const v = std.fmt.parseInt(i64, cg.s.lexeme(t), 10) catch 
                    return error.IntLiteralTooLarge;
                const rd = try cg.alloc();
                try cg.emitLiteral(rd, @bitCast(v));
                return rd;
            },
            .float_lit => unreachable, // TODO : support float in cvm
            .ident => |t| {
                // lookup type, 
                // allocate register, 
                // emit load based on type
                const v = cg.ctx.get(cg.s.lexeme(t)) orelse 
                    return error.UndefinedVariable;
                const rd = try cg.alloc();
                try cg.emitLoad(rd, v.addr);
                return rd;
            },
            inline 
            .add, 
            .sub, 
            .mul, 
            .div => |b, t| {
                const ra = (try cg.gen(b.lhs)).?;
                const rb = (try cg.gen(b.rhs)).?;
                // TODO : the @field trick will only work for binary ops that
                // have a node tag matching the instruction name. 
                // Other instructions will need a function mapping 
                // them to a series of instructions.
                try cg.emitR(@field(Op, @tagName(t)), ra, rb, ra);
                cg.free(rb);
                return ra;
            },
            .assign => |b| {
                const name = cg.s.ast.nodes[b.lhs].ident;
                const v = cg.ctx.get(cg.s.lexeme(name)) orelse
                    return error.UndefinedVariable;
                const r = (try cg.gen(b.rhs)).?;
                try cg.emitStore(r, v.addr);
                cg.free(r);
                return null;
            }
        }
    }
};

fn codegen(s: *const Sema, ctx: *Context) CodegenError![]Instruction {
    var cg: CG = .{
        .s = s,
        .ctx = ctx,
    };
    errdefer cg.out.deinit(ctx.gpa);

    if (try cg.gen(s.ast.root)) |r| std.debug.assert(r == 1);
    try cg.emit(.hlt, .{ .raw = 0 });

    return cg.out.toOwnedSlice(ctx.gpa);
}
//-----------------------------------------------
