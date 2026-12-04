#!/usr/bin/env ruby
# Regression test for issue #16: DAILY_REPORT.md:39 claims `./scripts/validate.sh`
# produces "43 test runs, all passing" for the Terraform modules/environment, but
# running `terraform test` for every dir `scripts/validate.sh` covers (modules/vpc,
# modules/eks, modules/irsa, environments/dev) actually produces 47 passing runs
# (10 + 22 + 7 + 8). The documented count silently drifted out of sync when
# terraform/modules/eks/tests/eks.tftest.hcl gained two more run blocks (issue #11)
# without DAILY_REPORT.md being updated.
#
# This test parses the real "N passed" totals out of real `terraform test` runs
# (the same command scripts/validate.sh runs, mocked-provider only, no AWS
# credentials needed) and compares their sum against the number DAILY_REPORT.md
# states, so the doc can never silently drift from reality again.
require 'minitest/autorun'
require 'open3'

REPO_ROOT = File.expand_path('../..', __dir__)
DAILY_REPORT_PATH = File.join(REPO_ROOT, 'DAILY_REPORT.md')

TERRAFORM_DIRS = [
  'terraform/modules/vpc',
  'terraform/modules/eks',
  'terraform/modules/irsa',
  'terraform/environments/dev',
].freeze

class DailyReportTerraformTestCountTest < Minitest::Test
  def test_documented_terraform_test_run_count_matches_actual_validate_sh_output
    documented_count = parse_documented_terraform_test_run_count
    actual_count = TERRAFORM_DIRS.sum { |dir| passed_count_for(dir) }

    assert_equal actual_count, documented_count, <<~MSG
      DAILY_REPORT.md states the Terraform test suite produces
      #{documented_count} test runs, but actually running `terraform test`
      for every dir scripts/validate.sh covers (#{TERRAFORM_DIRS.join(', ')})
      produces #{actual_count} passing test runs. Update DAILY_REPORT.md's
      stated Terraform test-run count to match reality.
    MSG
  end

  private

  def parse_documented_terraform_test_run_count
    content = File.read(DAILY_REPORT_PATH, encoding: 'UTF-8')
    match = content.match(/providers:\s*\*\*(\d+) test runs, all passing\*\*/)
    raise "could not find the documented Terraform test-run count in #{DAILY_REPORT_PATH}" unless match

    match[1].to_i
  end

  def passed_count_for(relative_dir)
    dir = File.join(REPO_ROOT, relative_dir)

    init_out, init_status = Open3.capture2e('terraform', 'init', '-input=false', '-backend=false', chdir: dir)
    raise "terraform init failed in #{relative_dir}:\n#{init_out}" unless init_status.success?

    test_out, test_status = Open3.capture2e('terraform', 'test', chdir: dir)
    raise "terraform test failed in #{relative_dir}:\n#{test_out}" unless test_status.success?

    plain_out = test_out.gsub(/\e\[[0-9;]*m/, '')
    match = plain_out.match(/Success!\s*(\d+)\s*passed,\s*0\s*failed\./)
    raise "could not parse a passed count out of `terraform test` output in #{relative_dir}:\n#{plain_out}" unless match

    match[1].to_i
  end
end
