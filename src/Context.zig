//! REPL context 

const std = @import("std");
const Allocator = std.mem.Allocator;

const compiler = @import("compiler.zig");
const Type = compiler.Type;

pub const Value = union {
    void: void,
    int: i64,
    float: f64,
    // function, ptr, ...
};

gpa: Allocator,
/// map of all variables and their types
types: std.StringHashMapUnmanaged(compiler.Type),
/// map of all variables and their values 
values: std.StringHashMapUnmanaged(Value),

pub fn init(gpa: Allocator) @This() {
    return .{
        .gpa = gpa,
        .variables = .empty,
    };
}

pub fn deinit(c: *@This()) void {
    c.variables.deinit(c.gpa);
}

/// set or add a variable and its type
pub fn setType(s: *@This(), name: []const u8, t: Type) !void {
    try s.types.put(s.gpa, name, t);
}

/// set or add a variable and its value
pub fn setValue(s: *@This(), name: []const u8, v: Value) !void {
    try s.values.put(s.gpa, name, v);
}
