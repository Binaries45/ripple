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
// TODO : we will have to store vm stack pointers or offsets to allow variables to be loaded after being set
/// map of all variables and their types
types: std.StringHashMapUnmanaged(compiler.Type),
/// map of all variables and their values 
values: std.StringHashMapUnmanaged(Value),

pub fn init(gpa: Allocator) @This() {
    return .{
        .gpa = gpa,
        .types = .empty,
        .values = .empty,
    };
}

pub fn deinit(c: *@This()) void {
    c.types.deinit(c.gpa);
    c.values.deinit(c.gpa);
}

/// set or add a variable and its type
pub fn setType(s: *@This(), name: []const u8, t: Type) !void {
    const gp = try s.types.getOrPut(s.gpa, name);
    if (!gp.found_existing) {
        gp.key_ptr.* = try s.gpa.dupe(u8, name);
    }
    gp.value_ptr.* = t;
}

/// set or add a variable and its value
pub fn setValue(s: *@This(), name: []const u8, v: Value) !void {
    try s.values.put(s.gpa, name, v);
}
