using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows.Forms;

namespace MilkSuiteLog
{
    // The app updating itself from the public GitHub releases, and installing itself on this PC.
    public sealed partial class MainForm
    {
        bool appCheckStarted, checkingApp;

        /// <summary>Is there a newer app? Half a minute after starting, then every 3 hours while it runs
        /// (it often sits in the tray for days, and a release can come out at any time).</summary>
        void StartAppCheck()
        {
            if (appCheckStarted) return;
            appCheckStarted = true;
            if (Installer.ThisIsPrivate || OnlyWow != null) return;   // private copies update by zip; tests stay offline
            var first = new System.Windows.Forms.Timer { Interval = 30000 };
            first.Tick += (s, e) => { first.Stop(); first.Dispose(); CheckAppUpdate(false); };
            first.Start();
            var again = new System.Windows.Forms.Timer { Interval = 15 * 60 * 1000 };   // looks every 15 min whether 3 hours have passed
            again.Tick += (s, e) => CheckAppUpdate(false);
            again.Start();
        }

        void CheckAppUpdate(bool asked)
        {
            if (checkingApp) return;
            if (Installer.ThisIsPrivate)
            {
                if (!asked) return;
                if (MessageBox.Show(this, "This is a private copy of MilkSuite Log, made to update by zip.\n\n" +
                        "Check the public version on GitHub anyway? If you install it, it replaces this copy, and anything made only for this copy may go.",
                        AppName, MessageBoxButtons.YesNo, MessageBoxIcon.Question, MessageBoxDefaultButton.Button2) != DialogResult.Yes) return;
            }
            if (!asked && !SelfUpdate.Due(settings.LastAppCheck, DateTime.Now)) return;
            if (!asked && pendingRelease != null) return;   // already told, waiting for a click
            checkingApp = true;
            if (asked) SetStatus("Checking GitHub for a newer MilkSuite Log...");
            ThreadPool.QueueUserWorkItem(_ =>
            {
                SelfUpdate.Release rel = null;
                string err = null;
                try { rel = SelfUpdate.Check(); }
                catch (Exception ex) { err = ex.Message; }
                try { BeginInvoke((Action)(() => AppUpdateFound(rel, err, asked))); } catch { }
            });
        }

        void AppUpdateFound(SelfUpdate.Release rel, string err, bool asked)
        {
            checkingApp = false;
            if (err != null)
            {
                if (asked) MessageBox.Show(this, "Couldn't check for updates: " + err, AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }
            settings.LastAppCheck = DateTime.Now;
            settings.Save(settingsFile);
            if (rel == null)
            {
                if (asked) { SetStatus("You have the newest MilkSuite Log (" + AppVersion + ")."); MessageBox.Show(this, "You have the newest MilkSuite Log (" + AppVersion + ").", AppName, MessageBoxButtons.OK, MessageBoxIcon.Information); }
                return;
            }
            if (!asked && settings.SkippedAppVersion == rel.Version) return;
            if (!asked && !Visible)
            {
                tray.ShowBalloonTip(10000, "MilkSuite Log " + rel.Version + " is out", "Open MilkSuite Log to see what's new and install it.", ToolTipIcon.Info);
                tray.BalloonTipClicked -= OnUpdateBalloon;
                pendingRelease = rel;
                tray.BalloonTipClicked += OnUpdateBalloon;
                return;
            }
            AskAppUpdate(rel);
        }

        SelfUpdate.Release pendingRelease;
        void OnUpdateBalloon(object s, EventArgs e)
        {
            tray.BalloonTipClicked -= OnUpdateBalloon;
            var rel = pendingRelease;
            pendingRelease = null;
            if (rel == null) return;
            ShowMain();
            AskAppUpdate(rel);
        }

        static string Plain(string markdown)
        {
            string s = (markdown ?? "").Replace("\r\n", "\n");
            s = Regex.Replace(s, @"\*\*(.+?)\*\*", "$1");
            s = Regex.Replace(s, @"`([^`]*)`", "$1");
            s = Regex.Replace(s, @"^#+\s*", "", RegexOptions.Multiline);
            s = Regex.Replace(s, @"^- ", "• ", RegexOptions.Multiline);
            return s.Trim().Replace("\n", "\r\n");
        }

        /// <summary>What's new, then Install now / Not now / Skip this version.</summary>
        void AskAppUpdate(SelfUpdate.Release rel)
        {
            DialogResult answer;
            using (var f = new Form())
            {
                f.Text = "MilkSuite Log " + rel.Version + " is out";
                f.Icon = Icon; f.Font = Font;
                f.StartPosition = FormStartPosition.CenterParent;
                f.ClientSize = new Size(620, 440);
                f.MinimizeBox = false; f.MaximizeBox = false;
                var top = new Label
                {
                    Dock = DockStyle.Top, Height = 54, Padding = new Padding(10, 10, 10, 0),
                    Text = "You have " + AppVersion + ". What's new in " + rel.Version + ":\n" +
                           "It downloads from MilkSuite's GitHub page, is checked against its published fingerprint, and keeps your settings and data."
                };
                var notes = new TextBox { Dock = DockStyle.Fill, Multiline = true, ReadOnly = true, ScrollBars = ScrollBars.Vertical, Text = Plain(rel.Notes), BackColor = SystemColors.Window };
                var buttons = new FlowLayoutPanel { Dock = DockStyle.Bottom, Height = 42, FlowDirection = FlowDirection.RightToLeft, Padding = new Padding(6) };
                var install = new Button { Text = "Install now", DialogResult = DialogResult.Yes, AutoSize = true };
                var later = new Button { Text = "Not now", DialogResult = DialogResult.Cancel, AutoSize = true };
                var skip = new Button { Text = "Skip this version", DialogResult = DialogResult.No, AutoSize = true };
                buttons.Controls.Add(later); buttons.Controls.Add(skip); buttons.Controls.Add(install);
                f.Controls.Add(notes); f.Controls.Add(top); f.Controls.Add(buttons);
                f.AcceptButton = install; f.CancelButton = later;
                answer = f.ShowDialog(this);
            }
            if (answer == DialogResult.No) { settings.SkippedAppVersion = rel.Version; settings.Save(settingsFile); SetStatus("Skipped MilkSuite Log " + rel.Version + "."); return; }
            if (answer != DialogResult.Yes) return;
            InstallRelease(rel);
        }

        void InstallRelease(SelfUpdate.Release rel)
        {
            SetStatus("Downloading MilkSuite Log " + rel.Version + "...");
            Cursor = Cursors.WaitCursor;
            string temp = Path.Combine(Path.GetTempPath(), "MilkSuiteLog");
            ThreadPool.QueueUserWorkItem(_ =>
            {
                string dir = null, err = null;
                try { dir = SelfUpdate.Fetch(rel, temp); }
                catch (Exception ex) { err = ex.Message; }
                try
                {
                    BeginInvoke((Action)(() =>
                    {
                        Cursor = Cursors.Default;
                        if (err != null)
                        {
                            SetStatus("The update wasn't installed: " + err);
                            MessageBox.Show(this, "The update wasn't installed: " + err + ".\n\nNothing was changed.", AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                            return;
                        }
                        SetStatus("Installing MilkSuite Log " + rel.Version + "...");
                        // the new app installs itself in the usual folder, then starts; it asks this one to close
                        try { Process.Start(Path.Combine(dir, "MilkSuiteLog.exe"), "--install-now"); }
                        catch (Exception ex) { MessageBox.Show(this, "Couldn't start the update: " + ex.Message, AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning); }
                    }));
                }
                catch { }
            });
        }

        /// <summary>The "Install on this PC" button: this copy installs itself (asks this window to close first).</summary>
        void InstallThisApp()
        {
            if (Installer.RunningInstalled) { MessageBox.Show(this, "This is the installed copy already.", AppName, MessageBoxButtons.OK, MessageBoxIcon.Information); return; }
            string there = Installer.InstalledVersion;
            if (Bundle.Newer(there, AppVersion))
            {
                MessageBox.Show(this, "MilkSuite Log " + there + " is already installed, newer than this " + AppVersion + ". Use its desktop shortcut.",
                    AppName, MessageBoxButtons.OK, MessageBoxIcon.Information);
                return;
            }
            if (MessageBox.Show(this, "Install this MilkSuite Log (" + AppVersion + ") on this PC, with desktop and Start menu shortcuts?" +
                    (there != null ? "\n\nIt replaces the installed " + there + "." : "") + "\n\nYour settings, logs, backups and WoW data are kept. The app restarts.",
                    AppName, MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes) return;
            Installer.ForgetNo();
            try { Process.Start(Application.ExecutablePath, "--install-now"); }
            catch (Exception ex) { MessageBox.Show(this, "Couldn't install: " + ex.Message, AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning); }
        }

        /// <summary>After a newer MilkSuite went in from a zip or folder: the addons kept with the app become that version too,
        /// so "Install the addons that came with this app" and the Parts page never put an older one back.</summary>
        void RefreshBundled(string staged, string version)
        {
            if (!Bundle.Newer(version, Bundle.AddOnsVersion)) return;
            if (Bundle.AddOns == null && !Installer.RunningInstalled) return;   // only the app's own folder, never a random download folder
            try { Bundle.Refresh(staged); }
            catch (Exception ex) { SetStatus("Installed. (Couldn't update the addons kept with the app: " + ex.Message + ")"); }
        }
    }
}
