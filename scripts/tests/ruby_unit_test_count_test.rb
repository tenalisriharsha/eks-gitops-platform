#!/usr/bin/env ruby
# Regression test for issue #22: PROGRESS.md:194 claims `./scripts/validate-gitops.sh`
# produces "26 Ruby unit tests in scripts/tests/", and DAILY_REPORT.md:44 makes the
# same "26 unit tests across three test files" claim. Actually running the three
# Ruby test files scripts/validate-gitops.sh covers (check_manifest_test.rb,
# helm_repo_setup_test.rb, check_drift_test.rb) produces 28 runs (18 + 3 + 7), not 26.
#
# This test parses the real "N runs" totals out of real `ruby` runs of those three
# files (the same files scripts/validate-gitops.sh runs) and compares their sum
# against the number each doc states, so neither doc can silently drift from
# reality again.
require 'minitest/autorun'
require 'open3'

REPO_ROOT = File.expand_path('../..', __dir__)
PROGRESS_MD_PATH = File.join(REPO_ROOT, 'PROGRESS.md')
DAILY_REPORT_PATH = File.join(REPO_ROOT, 'DAILY_REPORT.md')

RUBY_TEST_FILES = [
  'scripts/tests/check_manifest_test.rb',
  'scripts/tests/helm_repo_setup_test.rb',
  'scripts/tests/check_drift_test.rb',
].freeze

class RubyUnitTestCountTest < Minitest::Test
  def test_progress_md_documented_ruby_unit_test_count_matches_actual_validate_gitops_sh_output
    documented_count = parse_progress_md_documented_count
    actual_count = self.class.actual_ruby_unit_test_run_count

    assert_equal actual_count, documented_count, <<~MSG
      PROGRESS.md states `./scripts/validate-gitops.sh` runs
      #{documented_count} Ruby unit tests, but actually running the three
      test files it covers (#{RUBY_TEST_FILES.join(', ')}) produces
      #{actual_count} runs. Update PROGRESS.md's stated Ruby unit test
      count to match reality.
    MSG
  end

  def test_daily_report_md_documented_ruby_unit_test_count_matches_actual_validate_gitops_sh_output
    documented_count = parse_daily_report_documented_count
    actual_count = self.class.actual_ruby_unit_test_run_count

    assert_equal actual_count, documented_count, <<~MSG
      DAILY_REPORT.md states `./scripts/validate-gitops.sh` runs
      #{documented_count} unit tests, but actually running the three
      test files it covers (#{RUBY_TEST_FILES.join(', ')}) produces
      #{actual_count} runs. Update DAILY_REPORT.md's stated Ruby unit test
      count to match reality.
    MSG
  end

  private

  def parse_progress_md_documented_count
    content = File.read(PROGRESS_MD_PATH, encoding: 'UTF-8')
    match = content.match(/validate-gitops\.sh`:\s*(\d+) Ruby unit tests/)
    raise "could not find the documented Ruby unit test count in #{PROGRESS_MD_PATH}" unless match

    match[1].to_i
  end

  def parse_daily_report_documented_count
    content = File.read(DAILY_REPORT_PATH, encoding: 'UTF-8')
    match = content.match(/\*\*(\d+) unit tests across three test\s+files\*\*/)
    raise "could not find the documented Ruby unit test count in #{DAILY_REPORT_PATH}" unless match

    match[1].to_i
  end

  def self.actual_ruby_unit_test_run_count
    @actual_ruby_unit_test_run_count ||= RUBY_TEST_FILES.sum { |relative_path| run_count_for(relative_path) }
  end

  def self.run_count_for(relative_path)
    path = File.join(REPO_ROOT, relative_path)

    test_out, test_status = Open3.capture2e('ruby', path)
    raise "ruby #{relative_path} exited non-zero:\n#{test_out}" unless test_status.success?

    match = test_out.match(/(\d+) runs, \d+ assertions/)
    raise "could not parse a run count out of `ruby #{relative_path}` output:\n#{test_out}" unless match

    match[1].to_i
  end
end
