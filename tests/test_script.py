import pathlib, re, unittest
ROOT = pathlib.Path(__file__).resolve().parent.parent
BAT = (ROOT / "sync-time-by-ip.bat").read_text(encoding="utf-8")

class TestScript(unittest.TestCase):
    def test_no_dead_https_ip_api(self):
        # ip-api.com free endpoint has no HTTPS; calling it always fails
        self.assertNotIn("https://ip-api.com", BAT)
        self.assertNotIn("http://ip-api.com", BAT)
    def test_all_lookup_urls_https(self):
        urls = re.findall(r"https?://[^\s'\"]+", BAT)
        self.assertTrue(urls)
        self.assertTrue(all(u.startswith("https://") for u in urls), urls)
    def test_marker_and_dryrun(self):
        self.assertIn("::POWERSHELL_START_MARKER", BAT)
        self.assertIn("param([switch]$DryRun)", BAT)
        self.assertIn("Automatic-Time-backup.txt", BAT)
    def test_elevation_uses_full_path(self):
        self.assertIn("%~f0", BAT)
    def test_timezone_map_no_duplicate_keys(self):
        keys = re.findall(r"'([A-Za-z_]+)'='[^']+\|", BAT)
        self.assertGreater(len(keys), 60)
        self.assertEqual(len(keys), len(set(keys)), [k for k in keys if keys.count(k) > 1])
    def test_readmes_bilingual_limitations(self):
        self.assertIn("局限", (ROOT / "README.md").read_text(encoding="utf-8"))
        self.assertIn("Limitations", (ROOT / "README_EN.md").read_text(encoding="utf-8"))

if __name__ == "__main__":
    unittest.main()
