//! REPL context 

const std = @import("std");
const Allocator = std.mem.Allocator;

const compiler = @import("compiler.zig");
const Type = compiler.Type;

pub const Var = struct {
    ty  : compiler.Type,
    addr: u14,
};

gpa: Allocator,
// TODO : we will have to store vm stack pointers or offsets to allow variables to be loaded after being set
/// map of all variables and their types
variables: std.StringHashMapUnmanaged(Var),
/// next address to store a variable
next_addr: u15 = 0,

pub const ContextError = error {
    OutOfMemory,
};

pub fn init(gpa: Allocator) @This() {
    return .{
        .gpa       = gpa,
        .variables = .empty,
    };
}

pub fn deinit(c: *@This()) void {
    var it = c.variables.keyIterator();
    while (it.next()) |k| c.gpa.free(k.*);
    c.variables.deinit(c.gpa);
}

/// declare a variable and return its info from the context
pub fn declare(c: *@This(), name: []const u8, t: Type) ContextError!Var {
    if (c.variables.get(name)) |v| return v;
    if (c.next_addr > std.math.maxInt(u14)) return error.OutOfMemory;

    const k = try c.gpa.dupe(u8, name);
    errdefer c.gpa.free(k);

    const v: Var = .{
        .ty = t,
        .addr = @intCast(c.next_addr),
    };
    try c.variables.put(c.gpa, k, v);
    
    // TODO : bumps up by one word, eventual types may take up two words
    // and this will need a fix
    c.next_addr += 1;
    return v;
}

/// get a variable by its name
pub fn get(c: @This(), name: []const u8) ?Var {
    return c.variables.get(name);
}
