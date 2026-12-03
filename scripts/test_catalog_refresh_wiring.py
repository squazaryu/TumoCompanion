"""Guard explicit UI recheck entry points; HTTP behavior is tested by real XCTest."""
from pathlib import Path
import unittest

root = Path(__file__).resolve().parents[1] / "Sources/Features/Updates"


class CatalogRefreshWiringTests(unittest.TestCase):
    def test_community_retry_cannot_turn_a_failed_recheck_into_a_cache_hit(self):
        source = (root / "PluginUpdatesDetailView.swift").read_text()
        failure = source.split('case .failed(let m):', 1)[1].split('\n    }', 1)[0]
        self.assertIn('await updater.check(forceRemote: true)', failure)

    def test_packages_retry_rechecks_the_catalog_before_validation(self):
        source = (root / "TumoflipUpdaterView.swift").read_text()
        failure = source.split('case .failed(let m):', 1)[1].split('\n    }', 1)[0]
        self.assertIn('reload(recover: hasFileChannel, forceRemote: true)', failure)

    def test_firmware_catalog_retry_does_not_reuse_the_short_lived_cache(self):
        source = (root / "FirmwareLibraryView.swift").read_text()
        retry = source.split('private func retryLastTransfer()', 1)[1].split('@ViewBuilder', 1)[0]
        self.assertIn('library.refresh(forceRemote: true)', retry)

    def test_reopening_picker_refreshes_its_existing_release_list(self):
        source = (root / "PluginUpdatesDetailView.swift").read_text()
        self.assertIn('.task { await updater.loadAvailableReleases(forceRemote: true) }', source)


if __name__ == "__main__":
    unittest.main()
