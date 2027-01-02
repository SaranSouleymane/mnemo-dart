using System;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

[assembly: AssemblyTitle("Memora Prime")]
[assembly: AssemblyDescription("Installateur de Memora Prime")]
[assembly: AssemblyCompany("Memora Prime")]
[assembly: AssemblyProduct("Memora Prime")]
[assembly: AssemblyCopyright("Memora Prime")]
[assembly: System.Runtime.InteropServices.ComVisible(false)]

namespace MemoraPrimeSetup
{
    internal static class Installer
    {
        public const string AppName = "Memora Prime";
        public const string AppExeName = "mnemo_app.exe";
        public const string AppProcessName = "mnemo_app";
        public const string UninstallerName = "uninstall.exe";
        public const string RegApp = @"Software\Memora Prime";
        public const string RegUninstall = @"Software\Microsoft\Windows\CurrentVersion\Uninstall\Memora Prime";

        public static string CurrentVersion()
        {
            object[] attrs = Assembly.GetExecutingAssembly().GetCustomAttributes(typeof(AssemblyInformationalVersionAttribute), false);
            if (attrs.Length > 0)
            {
                string v = ((AssemblyInformationalVersionAttribute)attrs[0]).InformationalVersion;
                if (!string.IsNullOrEmpty(v)) return v;
            }
            Version ver = Assembly.GetExecutingAssembly().GetName().Version;
            return ver == null ? "" : ver.ToString(3);
        }

        public static string DefaultInstallDir()
        {
            return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"Programs\Memora Prime");
        }

        public static bool IsSafeInstallDir(string dir)
        {
            if (string.IsNullOrEmpty(dir)) return false;
            string full;
            try { full = Path.GetFullPath(dir).TrimEnd('\\'); } catch { return false; }
            string root = Path.GetPathRoot(full);
            if (string.IsNullOrEmpty(root)) return false;
            if (string.Equals(full, root.TrimEnd('\\'), StringComparison.OrdinalIgnoreCase)) return false;
            string leaf = Path.GetFileName(full);
            if (string.IsNullOrEmpty(leaf)) return false;
            return leaf.IndexOf("memora", StringComparison.OrdinalIgnoreCase) >= 0;
        }

        public static string ResolveInstallDir(string dirOverride)
        {
            if (!string.IsNullOrEmpty(dirOverride)) return Path.GetFullPath(dirOverride);
            string reg = ReadInstallDir();
            if (IsSafeInstallDir(reg)) return Path.GetFullPath(reg);
            return DefaultInstallDir();
        }

        private static string ReadInstallDir()
        {
            try
            {
                using (RegistryKey k = Registry.CurrentUser.OpenSubKey(RegApp))
                {
                    if (k != null) return k.GetValue("InstallDir") as string;
                }
            }
            catch { }
            return null;
        }

        public static bool IsAppRunning()
        {
            Process[] procs = Process.GetProcessesByName(AppProcessName);
            bool running = procs.Length > 0;
            foreach (Process p in procs)
            {
                try { p.Dispose(); } catch { }
            }
            return running;
        }

        public static void DoInstall(string dir, string version, IProgress<int> progress)
        {
            dir = Path.GetFullPath(dir).TrimEnd('\\');
            if (!IsSafeInstallDir(dir)) throw new InvalidOperationException("Dossier d'installation refusé : " + dir);

            // Mise à jour en place : l'ancien dossier d'installation est remplacé.
            // Les données de l'application vivent dans %APPDATA% et ne sont jamais touchées.
            if (Directory.Exists(dir)) DeleteDirectoryRobust(dir);
            Directory.CreateDirectory(dir);

            Report(progress, 0);
            ExtractPayload(dir, progress);
            WriteUninstaller(dir);
            CreateShortcuts(dir);
            WriteRegistry(dir, version);
            Report(progress, 100);
        }

        private static void ExtractPayload(string dir, IProgress<int> progress)
        {
            using (Stream res = Assembly.GetExecutingAssembly().GetManifestResourceStream("payload.zip"))
            {
                if (res == null) throw new InvalidOperationException("Archive de l'application introuvable dans l'installateur.");
                using (ZipArchive zip = new ZipArchive(res, ZipArchiveMode.Read))
                {
                    long total = 0;
                    foreach (ZipArchiveEntry e in zip.Entries)
                    {
                        if (!IsDirectoryEntry(e)) total += e.Length;
                    }

                    long done = 0;
                    string rootFull = dir + "\\";
                    byte[] buffer = new byte[131072];
                    foreach (ZipArchiveEntry e in zip.Entries)
                    {
                        string rel = e.FullName.Replace('/', '\\').TrimStart('\\');
                        if (rel.Length == 0) continue;
                        string target = Path.GetFullPath(Path.Combine(dir, rel));
                        if (IsDirectoryEntry(e))
                        {
                            if (!(target + "\\").StartsWith(rootFull, StringComparison.OrdinalIgnoreCase))
                                throw new InvalidDataException("Chemin invalide dans l'archive : " + e.FullName);
                            Directory.CreateDirectory(target);
                            continue;
                        }
                        if (!target.StartsWith(rootFull, StringComparison.OrdinalIgnoreCase))
                            throw new InvalidDataException("Chemin invalide dans l'archive : " + e.FullName);
                        Directory.CreateDirectory(Path.GetDirectoryName(target));
                        using (Stream src = e.Open())
                        using (FileStream dst = new FileStream(target, FileMode.Create, FileAccess.Write, FileShare.None, buffer.Length))
                        {
                            int n;
                            while ((n = src.Read(buffer, 0, buffer.Length)) > 0)
                            {
                                dst.Write(buffer, 0, n);
                                done += n;
                                if (progress != null && total > 0)
                                {
                                    int pct = (int)(done * 99 / total);
                                    if (pct > 99) pct = 99;
                                    progress.Report(pct);
                                }
                            }
                        }
                    }
                }
            }
        }

        private static bool IsDirectoryEntry(ZipArchiveEntry e)
        {
            return e.FullName.EndsWith("/") || e.FullName.EndsWith("\\");
        }

        private static void WriteUninstaller(string dir)
        {
            using (Stream res = Assembly.GetExecutingAssembly().GetManifestResourceStream("uninstaller.bin"))
            {
                if (res == null) throw new InvalidOperationException("Désinstalleur introuvable dans l'installateur.");
                using (FileStream f = new FileStream(Path.Combine(dir, UninstallerName), FileMode.Create, FileAccess.Write, FileShare.None))
                {
                    res.CopyTo(f);
                }
            }
        }

        private static void CreateShortcuts(string dir)
        {
            string exe = Path.Combine(dir, AppExeName);
            try
            {
                string folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), AppName);
                Directory.CreateDirectory(folder);
                CreateShortcut(Path.Combine(folder, AppName + ".lnk"), exe, dir);
                string desktop = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
                if (!string.IsNullOrEmpty(desktop))
                    CreateShortcut(Path.Combine(desktop, AppName + ".lnk"), exe, dir);
            }
            catch
            {
                // Un raccourci impossible ne doit pas annuler l'installation.
            }
        }

        private static void CreateShortcut(string lnkPath, string targetPath, string workDir)
        {
            Type shellType = Type.GetTypeFromProgID("WScript.Shell");
            if (shellType == null) return;
            object shell = Activator.CreateInstance(shellType);
            object sc = shellType.InvokeMember("CreateShortcut", BindingFlags.InvokeMethod, null, shell, new object[] { lnkPath });
            Type scType = sc.GetType();
            scType.InvokeMember("TargetPath", BindingFlags.SetProperty, null, sc, new object[] { targetPath });
            scType.InvokeMember("WorkingDirectory", BindingFlags.SetProperty, null, sc, new object[] { workDir });
            scType.InvokeMember("IconLocation", BindingFlags.SetProperty, null, sc, new object[] { targetPath + ",0" });
            scType.InvokeMember("Description", BindingFlags.SetProperty, null, sc, new object[] { AppName });
            scType.InvokeMember("Save", BindingFlags.InvokeMethod, null, sc, null);
        }

        private static void WriteRegistry(string dir, string version)
        {
            string exe = Path.Combine(dir, AppExeName);
            string uninst = Path.Combine(dir, UninstallerName);
            using (RegistryKey k = Registry.CurrentUser.CreateSubKey(RegApp))
            {
                k.SetValue("InstallDir", dir);
                k.SetValue("Version", version);
            }
            using (RegistryKey k = Registry.CurrentUser.CreateSubKey(RegUninstall))
            {
                k.SetValue("DisplayName", AppName);
                k.SetValue("DisplayVersion", version);
                k.SetValue("Publisher", AppName);
                k.SetValue("DisplayIcon", exe);
                k.SetValue("InstallLocation", dir);
                k.SetValue("UninstallString", "\"" + uninst + "\"");
                k.SetValue("QuietUninstallString", "\"" + uninst + "\" /S");
                k.SetValue("NoModify", 1, RegistryValueKind.DWord);
                k.SetValue("NoRepair", 1, RegistryValueKind.DWord);
                k.SetValue("EstimatedSize", EstimateSizeKb(dir), RegistryValueKind.DWord);
            }
        }

        private static int EstimateSizeKb(string dir)
        {
            long total = 0;
            try
            {
                foreach (string f in Directory.GetFiles(dir, "*", SearchOption.AllDirectories))
                {
                    try { total += new FileInfo(f).Length; } catch { }
                }
            }
            catch { }
            int kb = (int)(total / 1024);
            return kb > 0 ? kb : 1;
        }

        public static void DeleteDirectoryRobust(string dir)
        {
            Exception last = null;
            for (int attempt = 0; attempt < 4; attempt++)
            {
                try
                {
                    if (!Directory.Exists(dir)) return;
                    foreach (string f in Directory.GetFiles(dir, "*", SearchOption.AllDirectories))
                    {
                        try { File.SetAttributes(f, FileAttributes.Normal); } catch { }
                    }
                    Directory.Delete(dir, true);
                    return;
                }
                catch (Exception ex)
                {
                    last = ex;
                    Thread.Sleep(250);
                }
            }
            if (last != null) throw last;
        }

        private static void Report(IProgress<int> progress, int value)
        {
            if (progress != null) progress.Report(value);
        }
    }

    internal static class Program
    {
        [STAThread]
        private static int Main(string[] args)
        {
            bool silent = false;
            string dirOverride = null;
            foreach (string raw in args)
            {
                string a = raw.Trim();
                if (a.Equals("/S", StringComparison.OrdinalIgnoreCase)
                    || a.Equals("/silent", StringComparison.OrdinalIgnoreCase)
                    || a.Equals("--silent", StringComparison.OrdinalIgnoreCase))
                {
                    silent = true;
                }
                else if (a.StartsWith("/DIR=", StringComparison.OrdinalIgnoreCase))
                {
                    dirOverride = a.Substring(5).Trim('"');
                }
            }

            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);

            string version = Installer.CurrentVersion();
            string dir = Installer.ResolveInstallDir(dirOverride);
            if (!Installer.IsSafeInstallDir(dir))
            {
                if (!silent) MessageBox.Show("Dossier d'installation invalide :\n" + dir, Installer.AppName, MessageBoxButtons.OK, MessageBoxIcon.Error);
                return 3;
            }
            if (Installer.IsAppRunning())
            {
                if (!silent)
                    MessageBox.Show(Installer.AppName + " est ouvert. Ferme l'application puis relance l'installation pour appliquer la mise à jour.", Installer.AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return 2;
            }

            if (silent)
            {
                try
                {
                    Installer.DoInstall(dir, version, null);
                    return 0;
                }
                catch (Exception ex)
                {
                    try { File.WriteAllText(Path.Combine(Path.GetTempPath(), "MemoraPrime-Setup-erreur.log"), ex.ToString()); } catch { }
                    return 1;
                }
            }

            SetupForm form = new SetupForm(dir, version);
            Application.Run(form);
            return form.ExitCode;
        }
    }

    internal sealed class SetupForm : Form
    {
        private enum Step { Welcome, Installing, Done }

        private static readonly Color Teal = Color.FromArgb(0x16, 0x6B, 0x5A);
        private static readonly Color TealFonce = Color.FromArgb(0x0E, 0x4F, 0x43);
        private static readonly Color TealSurvol = Color.FromArgb(0x12, 0x58, 0x4A);
        private static readonly Color Fond = Color.FromArgb(0xF7, 0xF8, 0xF6);
        private static readonly Color Texte = Color.FromArgb(0x18, 0x21, 0x1E);
        private static readonly Color TexteAttenue = Color.FromArgb(0x67, 0x71, 0x6D);
        private static readonly Color Bordure = Color.FromArgb(0xE6, 0xE9, 0xE5);

        private readonly string installDir;
        private readonly string version;
        private Step step = Step.Welcome;

        private Label headingLabel;
        private Label bodyLabel;
        private Label pathLabel;
        private Label noteLabel;
        private Label statusLabel;
        private TealProgressBar progressBar;
        private Label percentLabel;
        private CheckBox launchCheck;
        private Button primaryButton;
        private Button cancelButton;

        public int ExitCode { get; private set; }

        public SetupForm(string installDir, string version)
        {
            this.installDir = installDir;
            this.version = version;
            ExitCode = 1;

            Text = "Installation de " + Installer.AppName;
            Font = new Font("Segoe UI", 9.75f, FontStyle.Regular, GraphicsUnit.Point);
            ClientSize = new Size(540, 372);
            FormBorderStyle = FormBorderStyle.FixedSingle;
            MaximizeBox = false;
            StartPosition = FormStartPosition.CenterScreen;
            BackColor = Fond;
            AutoScaleMode = AutoScaleMode.None;
            try { Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }

            BuildUi();
            ApplyStep();
        }

        private void BuildUi()
        {
            GradientPanel banner = new GradientPanel();
            banner.Location = new Point(0, 0);
            banner.Size = new Size(540, 96);
            banner.Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right;
            Controls.Add(banner);

            try
            {
                using (Icon ico = Icon.ExtractAssociatedIcon(Application.ExecutablePath))
                {
                    if (ico != null)
                    {
                        PictureBox logo = new PictureBox();
                        logo.Image = ico.ToBitmap();
                        logo.SizeMode = PictureBoxSizeMode.StretchImage;
                        logo.BackColor = Color.Transparent;
                        logo.Location = new Point(30, 30);
                        logo.Size = new Size(36, 36);
                        banner.Controls.Add(logo);
                    }
                }
            }
            catch { }

            Label title = new Label();
            title.Text = Installer.AppName;
            title.Font = new Font("Segoe UI", 22f, FontStyle.Bold, GraphicsUnit.Point);
            title.ForeColor = Color.White;
            title.BackColor = Color.Transparent;
            title.AutoSize = true;
            title.Location = new Point(80, 16);
            banner.Controls.Add(title);

            Label subtitle = new Label();
            subtitle.Text = "Installation — version " + version;
            subtitle.Font = new Font("Segoe UI", 10f, FontStyle.Regular, GraphicsUnit.Point);
            subtitle.ForeColor = Color.FromArgb(230, 255, 255, 255);
            subtitle.BackColor = Color.Transparent;
            subtitle.AutoSize = true;
            subtitle.Location = new Point(82, 58);
            banner.Controls.Add(subtitle);

            headingLabel = new Label();
            headingLabel.Location = new Point(32, 118);
            headingLabel.Size = new Size(476, 32);
            headingLabel.Font = new Font("Segoe UI", 14f, FontStyle.Bold, GraphicsUnit.Point);
            headingLabel.ForeColor = Texte;
            Controls.Add(headingLabel);

            bodyLabel = new Label();
            bodyLabel.Location = new Point(32, 158);
            bodyLabel.Size = new Size(476, 110);
            bodyLabel.ForeColor = TexteAttenue;
            bodyLabel.UseMnemonic = false;
            Controls.Add(bodyLabel);

            pathLabel = new Label();
            pathLabel.Location = new Point(32, 200);
            pathLabel.Size = new Size(476, 36);
            pathLabel.BackColor = Color.White;
            pathLabel.ForeColor = Texte;
            pathLabel.BorderStyle = BorderStyle.FixedSingle;
            pathLabel.Padding = new Padding(8, 6, 8, 6);
            pathLabel.TextAlign = ContentAlignment.MiddleLeft;
            pathLabel.AutoEllipsis = true;
            Controls.Add(pathLabel);

            noteLabel = new Label();
            noteLabel.Location = new Point(32, 250);
            noteLabel.Size = new Size(476, 48);
            noteLabel.ForeColor = TexteAttenue;
            noteLabel.Text = "Une version déjà installée est remplacée sur place. Tes cours, flashcards et réglages sont conservés.";
            Controls.Add(noteLabel);

            statusLabel = new Label();
            statusLabel.Location = new Point(32, 162);
            statusLabel.Size = new Size(476, 26);
            statusLabel.Font = new Font("Segoe UI", 10.5f, FontStyle.Bold, GraphicsUnit.Point);
            statusLabel.ForeColor = Texte;
            statusLabel.Text = "Installation en cours…";
            Controls.Add(statusLabel);

            progressBar = new TealProgressBar();
            progressBar.Location = new Point(32, 200);
            progressBar.Size = new Size(476, 12);
            Controls.Add(progressBar);

            percentLabel = new Label();
            percentLabel.Location = new Point(32, 222);
            percentLabel.Size = new Size(476, 22);
            percentLabel.ForeColor = TexteAttenue;
            percentLabel.Text = "0 %";
            Controls.Add(percentLabel);

            launchCheck = new CheckBox();
            launchCheck.Location = new Point(32, 280);
            launchCheck.AutoSize = true;
            launchCheck.Checked = true;
            launchCheck.ForeColor = Texte;
            launchCheck.Text = "Lancer " + Installer.AppName;
            Controls.Add(launchCheck);

            primaryButton = new Button();
            primaryButton.Size = new Size(136, 40);
            primaryButton.Location = new Point(372, 312);
            primaryButton.FlatStyle = FlatStyle.Flat;
            primaryButton.FlatAppearance.BorderSize = 0;
            primaryButton.FlatAppearance.MouseOverBackColor = TealSurvol;
            primaryButton.FlatAppearance.MouseDownBackColor = TealFonce;
            primaryButton.BackColor = Teal;
            primaryButton.ForeColor = Color.White;
            primaryButton.Font = new Font("Segoe UI", 10f, FontStyle.Bold, GraphicsUnit.Point);
            primaryButton.Cursor = Cursors.Hand;
            primaryButton.Text = "Installer";
            primaryButton.UseVisualStyleBackColor = false;
            primaryButton.Click += delegate { OnPrimaryClick(); };
            Controls.Add(primaryButton);

            cancelButton = new Button();
            cancelButton.Size = new Size(110, 40);
            cancelButton.Location = new Point(250, 312);
            cancelButton.FlatStyle = FlatStyle.Flat;
            cancelButton.FlatAppearance.BorderSize = 1;
            cancelButton.FlatAppearance.BorderColor = Bordure;
            cancelButton.FlatAppearance.MouseOverBackColor = Color.FromArgb(0xEE, 0xF3, 0xF1);
            cancelButton.FlatAppearance.MouseDownBackColor = Bordure;
            cancelButton.BackColor = Color.White;
            cancelButton.ForeColor = Texte;
            cancelButton.Font = new Font("Segoe UI", 10f, FontStyle.Regular, GraphicsUnit.Point);
            cancelButton.Cursor = Cursors.Hand;
            cancelButton.Text = "Annuler";
            cancelButton.UseVisualStyleBackColor = false;
            cancelButton.Click += delegate { Close(); };
            Controls.Add(cancelButton);

            FormClosing += OnFormClosing;
        }

        private void ApplyStep()
        {
            bool welcome = step == Step.Welcome;
            bool installing = step == Step.Installing;
            bool done = step == Step.Done;

            headingLabel.Visible = !installing;
            bodyLabel.Visible = welcome || done;
            pathLabel.Visible = welcome;
            noteLabel.Visible = welcome;
            statusLabel.Visible = installing;
            progressBar.Visible = installing;
            percentLabel.Visible = installing;
            launchCheck.Visible = done;
            primaryButton.Visible = welcome || done;
            cancelButton.Visible = welcome;
            primaryButton.Enabled = !installing;

            if (welcome)
            {
                headingLabel.Text = "Installer " + Installer.AppName + " sur cet ordinateur";
                bodyLabel.Size = new Size(476, 30);
                bodyLabel.Text = Installer.AppName + " sera installé dans le dossier ci-dessous.";
                pathLabel.Text = installDir;
                primaryButton.Text = "Installer";
                AcceptButton = primaryButton;
            }
            else if (done)
            {
                headingLabel.Text = Installer.AppName + " est installé";
                bodyLabel.Size = new Size(476, 110);
                bodyLabel.Text = "Version " + version + " installée dans :\n" + installDir + "\n\nTes cours, flashcards et réglages sont conservés.";
                primaryButton.Text = "Terminer";
                AcceptButton = primaryButton;
            }
            else
            {
                AcceptButton = null;
                progressBar.Value = 0;
                percentLabel.Text = "0 %";
            }
        }

        private void OnPrimaryClick()
        {
            if (step == Step.Welcome) StartInstall();
            else if (step == Step.Done) Finish();
        }

        private void StartInstall()
        {
            if (Installer.IsAppRunning())
            {
                MessageBox.Show(this, Installer.AppName + " est ouvert. Ferme l'application puis relance l'installation pour appliquer la mise à jour.", Installer.AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }

            step = Step.Installing;
            ApplyStep();

            Progress<int> progress = new Progress<int>(delegate(int v) { OnProgress(v); });
            Thread t = new Thread(delegate()
            {
                try
                {
                    Installer.DoInstall(installDir, version, progress);
                    BeginInvoke(new Action(delegate { OnInstallDone(); }));
                }
                catch (Exception ex)
                {
                    BeginInvoke(new Action(delegate { OnInstallError(ex); }));
                }
            });
            t.IsBackground = true;
            t.Start();
        }

        private void OnProgress(int v)
        {
            progressBar.Value = v;
            percentLabel.Text = v + " %";
        }

        private void OnInstallDone()
        {
            step = Step.Done;
            ExitCode = 0;
            ApplyStep();
        }

        private void OnInstallError(Exception ex)
        {
            step = Step.Welcome;
            ApplyStep();
            MessageBox.Show(this, "L'installation a échoué :\n" + ex.Message, Installer.AppName, MessageBoxButtons.OK, MessageBoxIcon.Error);
        }

        private void Finish()
        {
            if (launchCheck.Checked)
            {
                try
                {
                    string exe = Path.Combine(installDir, Installer.AppExeName);
                    ProcessStartInfo psi = new ProcessStartInfo(exe);
                    psi.WorkingDirectory = installDir;
                    psi.UseShellExecute = true;
                    Process.Start(psi);
                }
                catch { }
            }
            Close();
        }

        private void OnFormClosing(object sender, FormClosingEventArgs e)
        {
            if (step == Step.Installing) e.Cancel = true;
        }
    }

    internal sealed class GradientPanel : Panel
    {
        public GradientPanel()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true);
        }

        protected override void OnPaintBackground(PaintEventArgs e)
        {
            using (LinearGradientBrush brush = new LinearGradientBrush(
                new Rectangle(0, 0, Math.Max(1, Width), Math.Max(1, Height)),
                Color.FromArgb(0x16, 0x6B, 0x5A),
                Color.FromArgb(0x0E, 0x4F, 0x43),
                LinearGradientMode.Horizontal))
            {
                e.Graphics.FillRectangle(brush, ClientRectangle);
            }
        }
    }

    internal sealed class TealProgressBar : Control
    {
        private int value;

        public int Value
        {
            get { return value; }
            set
            {
                int v = value;
                if (v < 0) v = 0;
                if (v > 100) v = 100;
                if (this.value != v)
                {
                    this.value = v;
                    Invalidate();
                }
            }
        }

        public TealProgressBar()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true);
            Height = 12;
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            Rectangle rect = new Rectangle(0, 0, Width - 1, Height - 1);
            if (rect.Width <= 0 || rect.Height <= 0) return;
            int radius = Math.Min(rect.Height, rect.Width) / 2;
            using (GraphicsPath path = RoundedPath(rect, radius))
            using (SolidBrush bg = new SolidBrush(Color.FromArgb(0xE6, 0xF2, 0xEE)))
            {
                g.FillPath(bg, path);
                int fillWidth = (int)Math.Round(rect.Width * (value / 100.0));
                if (fillWidth > 0)
                {
                    g.SetClip(path);
                    using (SolidBrush fg = new SolidBrush(Color.FromArgb(0x16, 0x6B, 0x5A)))
                    {
                        g.FillRectangle(fg, rect.X, rect.Y, fillWidth, rect.Height);
                    }
                    g.ResetClip();
                }
            }
        }

        private static GraphicsPath RoundedPath(Rectangle r, int radius)
        {
            int d = radius * 2;
            GraphicsPath p = new GraphicsPath();
            p.AddArc(r.X, r.Y, d, d, 180, 90);
            p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
            p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
            p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
            p.CloseFigure();
            return p;
        }
    }
}
