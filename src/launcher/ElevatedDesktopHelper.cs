using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;

internal static class ElevatedDesktopHelper
{
    private const string HelperMode = "elevated";

    private static int Main()
    {
        try
        {
            string exe = Assembly.GetExecutingAssembly().Location;
            string binDir = Path.GetDirectoryName(exe);
            string root = Path.GetFullPath(Path.Combine(binDir, ".."));
            string helper = Path.Combine(root, "src", "helper", "Helper.ps1");
            if (!File.Exists(helper))
            {
                Console.Error.WriteLine("找不到 Helper.ps1：" + helper);
                Console.WriteLine("按 Enter 关闭。");
                Console.ReadLine();
                return 2;
            }

            string powershell = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.System),
                "WindowsPowerShell", "v1.0", "powershell.exe");

            var psi = new ProcessStartInfo();
            psi.FileName = powershell;
            psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -NoExit -File \"" + helper + "\" -Mode " + HelperMode;
            psi.UseShellExecute = false;
            psi.WorkingDirectory = root;

            var p = Process.Start(psi);
            if (p == null)
            {
                Console.Error.WriteLine("未能启动提权桌面助手。");
                Console.WriteLine("按 Enter 关闭。");
                Console.ReadLine();
                return 3;
            }
            p.WaitForExit();
            return p.ExitCode;
        }
        catch (Exception ex)
        {
            Console.Error.WriteLine(ex.ToString());
            Console.WriteLine("按 Enter 关闭。");
            Console.ReadLine();
            return 1;
        }
    }
}
