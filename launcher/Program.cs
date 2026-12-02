// ZoraUP – launcher.
// Uruchamia silnik aplikacji (src/ZoraUP.ps1, wbudowany jako zasób) wewnątrz tego procesu,
// bez okna konsoli. Kompilowany przez GitHub Actions wbudowanym w Windows kompilatorem csc.exe.

using System;
using System.IO;
using System.Reflection;
using System.Text;
using System.Threading;
using System.Management.Automation;
using System.Management.Automation.Runspaces;
using System.Windows.Forms;

[assembly: AssemblyTitle("ZoraUP")]
[assembly: AssemblyDescription("ZoraUP – diagnostyka i optymalizacja pingu w Fortnite")]
[assembly: AssemblyProduct("ZoraUP")]
[assembly: AssemblyCompany("ZoraUP")]
[assembly: AssemblyCopyright("ZoraUP")]
[assembly: AssemblyVersion("4.0.0.0")]
[assembly: AssemblyFileVersion("4.0.0.0")]

namespace ZoraUP
{
    internal static class Program
    {
        [STAThread]
        private static int Main(string[] args)
        {
            bool debug = false;
            foreach (string a in args)
            {
                if (string.Equals(a, "--debug", StringComparison.OrdinalIgnoreCase)) debug = true;
            }

            bool createdNew;
            using (Mutex mutex = new Mutex(true, "Local\\ZoraUP_SingleInstance", out createdNew))
            {
                if (!createdNew)
                {
                    MessageBox.Show("ZoraUP jest już uruchomiony.", "ZoraUP", MessageBoxButtons.OK, MessageBoxIcon.Information);
                    return 0;
                }

                int code = Run(debug);
                Environment.Exit(code);
                return code;
            }
        }

        private static string LoadScript()
        {
            Assembly asm = Assembly.GetExecutingAssembly();
            using (Stream s = asm.GetManifestResourceStream("ZoraUP.ps1"))
            {
                if (s == null) throw new InvalidOperationException("Brak wbudowanego skryptu ZoraUP.ps1.");
                using (StreamReader r = new StreamReader(s, Encoding.UTF8, true))
                {
                    return r.ReadToEnd();
                }
            }
        }

        private static bool SelfTest
        {
            get { return Environment.GetEnvironmentVariable("ZORAUP_SELFTEST") == "1"; }
        }

        private static int Run(bool debug)
        {
            string selfLog = Path.Combine(Path.GetTempPath(), "ZoraUP-selftest.txt");
            try
            {
                string script = LoadScript();
                InitialSessionState iss = InitialSessionState.CreateDefault();
                using (Runspace rs = RunspaceFactory.CreateRunspace(iss))
                {
                    rs.ApartmentState = ApartmentState.STA;
                    rs.ThreadOptions = PSThreadOptions.UseCurrentThread;
                    rs.Open();

                    using (PowerShell ps = PowerShell.Create())
                    {
                        ps.Runspace = rs;
                        ps.AddScript("Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force -ErrorAction SilentlyContinue");
                        ps.Invoke();
                        ps.Commands.Clear();
                        ps.Streams.Error.Clear();

                        ps.AddScript(script);
                        var output = ps.Invoke();

                        if (SelfTest)
                        {
                            StringBuilder so = new StringBuilder();
                            so.AppendLine("HOSTED-OK");
                            foreach (PSObject o in output) so.AppendLine(o == null ? "" : o.ToString());
                            File.WriteAllText(selfLog, so.ToString(), Encoding.UTF8);
                        }

                        if (debug && ps.Streams.Error.Count > 0)
                        {
                            StringBuilder sb = new StringBuilder();
                            int n = 0;
                            foreach (ErrorRecord er in ps.Streams.Error)
                            {
                                int line = er.InvocationInfo != null ? er.InvocationInfo.ScriptLineNumber : 0;
                                sb.AppendLine("linia " + line + ": " + er.Exception.Message);
                                if (++n >= 40) break;
                            }
                            string path = Path.Combine(Path.GetTempPath(), "ZoraUP-debug.txt");
                            File.WriteAllText(path, sb.ToString(), Encoding.UTF8);
                            MessageBox.Show("Zapisano dziennik błędów:\n" + path, "ZoraUP – tryb diagnostyczny", MessageBoxButtons.OK, MessageBoxIcon.Information);
                        }
                    }
                }
                return 0;
            }
            catch (Exception ex)
            {
                if (SelfTest)
                {
                    File.WriteAllText(selfLog, "HOSTED-FAIL\r\n" + ex.ToString(), Encoding.UTF8);
                    return 3;
                }
                MessageBox.Show("ZoraUP nie mógł się uruchomić.\n\n" + ex.Message +
                                "\n\nZrób zrzut ekranu i zgłoś błąd na GitHubie (Lizqk054319/FortnitePing).",
                                "ZoraUP", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return 1;
            }
        }
    }
}
