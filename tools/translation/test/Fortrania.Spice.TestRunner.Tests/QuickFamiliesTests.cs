using Shouldly;

namespace Fortrania.Spice.TestRunner.Tests;

/// <summary>
/// The quick set of the toolkit's own test families, translated, run as a
/// test: every family but those listed as slow, each in an instance of its
/// own with its files in memory, as the runner runs them. It is the widest
/// check there is of what the translation does, and takes the place of the
/// unit tests a translated library has none of.
/// </summary>
public sealed class QuickFamiliesTests
{
    [Fact]
    public void Run_WhenTheQuickFamiliesAreRun_ShouldPassEveryOne()
    {
        // Arrange: what the runner prints is kept, to be shown where a
        // family fails.
        var options = RunnerOptions.Parse(["--quick"]).ShouldNotBeNull();
        var before = Console.Out;
        using var printed = new StringWriter();
        Console.SetOut(printed);

        // Act
        int ended;
        try
        {
            ended = Runner.Run(options);
        }
        finally
        {
            Console.SetOut(before);
        }

        // Assert
        ended.ShouldBe(0, printed.ToString());
    }
}
