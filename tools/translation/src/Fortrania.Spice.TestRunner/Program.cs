using Fortrania.Spice.TestRunner;

// Runs the families of the toolkit's own test program, translated, without
// its main program: any of them by name, each in an instance of its own.
//
//   [family ...]     the families to run; all of them when none is named
//   --quick          leaves out the families listed in slow-families.txt
//   --disk           files on disk in the working folder, one family after
//                    another, as the test program itself runs; otherwise
//                    files are kept in memory and families run side by side
//   --local-buffers <balanced|stack|arena>
//                    where procedures keep their local buffers: the large
//                    ones in the context's arena and the rest on the stack
//                    by default, or all of them in the one place
//   --stack-size <kb>
//                    the stack each family's thread is given, in kilobytes
//   --jobs <n>       how many run at once; the number of processors by default
//   --buffer-size <bytes>
//                    the buffer a file on disk is given, 0 for none; the
//                    runtime's own by default
//   --file-identity <system|name>
//                    what a file on disk is known by: what the operating
//                    system knows it by, or its name; the runtime's own
//                    by default
//   --times <file>   writes each family's result, time and compiling time to a file
//   --verbose        prints each family as it ends
//   --list           lists the families and runs none
if (RunnerOptions.Parse(args) is not { } options)
{
    Console.Error.WriteLine("Usage: [--quick] [--disk] [--local-buffers <balanced|stack|arena>] [--stack-size <kb>] [--jobs <n>] [--buffer-size <bytes>] [--file-identity <system|name>] [--times <file>] [--verbose] [--list] [family ...]");
    return 2;
}

return Runner.Run(options);
