const std = @import("std");
const Io = std.Io;

const cvm = @import("charmVM");

const compiler = @import("compiler.zig");
const MAX_EXPR_LEN = compiler.MAX_EXPR_LEN;

const Context = @import("Context.zig");

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    const io = init.io;

    // input ------------------------------------
    var in: [MAX_EXPR_LEN]u8 = @splat(0);
    var reader = Io.File.stdin().reader(io, &in);
    const stdin = &reader.interface;
    //-------------------------------------------
    
    // output -----------------------------------
    var out: [256]u8 = undefined;
    var writer = Io.File.stdout().writer(io, &out);
    const stdout = &writer.interface;
    //-------------------------------------------

    // vm ---------------------------------------
    var vm = try cvm.VM.init(gpa);
    defer vm.deinit(gpa);
    // ------------------------------------------

    // context ----------------------------------
    var ctx: Context = .init(gpa);
    defer ctx.deinit();
    //-------------------------------------------
    
    while (true) {
        // TODO : ansi could made this really nice
        // read input
        try stdout.writeAll("> ");
        try stdout.flush();
       
        _ = stdin.takeDelimiterExclusive('\n') catch |e| {
            switch (e) {
                error.EndOfStream => break,
                // TODO : this error will only happen when >256 bytes
                // are input, make sure that this is instead capped at 255
                error.StreamTooLong => {
                    try stdout.writeAll(
                        \\ERROR : input expressions must be no 
                        \\longer than 255 bytes
                    );
                    try stdout.flush();
                    
                    _ = try stdin.discardDelimiterExclusive('\n');
                    continue;
                },
                else => return e,
            }
        };
        // FIXME : if ctrl+D is pressed when there is text 
        // in the input field we get an error.
        stdin.toss(1);

        // compile input
        const code = compiler.compile(in, &ctx) catch |err| switch (err) {
            // TODO : handle errors with proper messages
            else => return,
        };
        defer ctx.gpa.free(code.instructions);
        
        // run input
        vm.run(code.instructions);

        // print result 
        switch (code.result_type) {
            .void => {},
            .int => std.debug.print("{d}\n", .{@as(i64, @bitCast(vm.regs[1]))}),
            .float => std.debug.print("{d}\n", .{@as(f64, @bitCast(vm.regs[1]))}),
        }

        // reset
        @memset(&in, 0);
        vm.pc = 0;
    }
}
