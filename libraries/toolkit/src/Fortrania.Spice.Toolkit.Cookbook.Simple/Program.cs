// SPDX-License-Identifier: Apache-2.0
using Fortrania.Runtime;
using Fortrania.Spice.Toolkit.Cookbook.Simple;

// The toolkit's program simple, started as the FORTRAN was: with the console,
// its command line, and leave to run commands.
using var io = new FortranIO(new FortranIOOptions { DefaultProvider = nameof(DiskFileProvider) }, FortranHeap.Native, [new DiskFileProvider()]);
using var context = new FortranContext(FortranContextOptions.Standalone, FortranClock.System, FortranHeap.Native, io);
try
{
    context.GetOrCreate<SimpleMain>().SIMPLE();
    return 0;
}
catch (FortranStopException stop)
{
    return stop.ExitCode;
}
