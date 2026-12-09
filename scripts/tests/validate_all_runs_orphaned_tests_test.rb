#!/usr/bin/env ruby
# Regression test for issue #21: scripts/tests/validate_wiring_test.rb (added
# for issue #15, to guard terraform/tests/required_version_test.rb being
# wired into `make validate-all`) and terraform/tests/daily_report_terraform_test_count_test.rb
# (added for issue #16, to guard DAILY_REPORT.md's Terraform test-run count
# from drifting) are themselves never invoked by scripts/validate.sh,
# scripts/validate-gitops.sh, the Makefile, or .github/workflows/validate.yml.
# Both exist and pass when run directly, but `make validate-all` -- the only
# command CI runs -- never exercises either one, so a regression either test
# was written to catch can land and CI stays green.
#
# This stubs out `ruby`, `terraform`, and `helm` with no-op binaries (so the
# run is fast and needs no network / real Terraform binaries) and drives the
# *real* `make validate-all` entrypoint, recording every `ruby <args>`
# invocation made along the way. It then asserts that invocations targeted
# both scripts/tests/validate_wiring_test.rb and
# terraform/tests/daily_report_terraform_test_count_test.rb -- i.e. the
# documented validation flow actually exercises both files, regardless of
# which script/Makefile target is the one that ends up invoking them.
require 'minitest/autorun'
require 'open3'
require 'tmpdir'
require 'fileutils'

REPO_ROOT = File.expand_path('../..', __dir__)

class ValidateAllRunsOrphanedTestsTest < Minitest::Test
  def test_make_validate_all_exercises_validate_wiring_test
    invocations = capture_ruby_invocations_from_make_validate_all

    assert_match(
      %r{scripts/tests/validate_wiring_test\.rb},
      invocations,
      "`make validate-all` never invoked `ruby .../scripts/tests/validate_wiring_test.rb`.\n" \
      "ruby invocations actually made:\n#{invocations.empty? ? '(none)' : invocations}"
    )
  end

  def test_make_validate_all_exercises_daily_report_terraform_test_count_test
    invocations = capture_ruby_invocations_from_make_validate_all

    assert_match(
      %r{terraform/tests/daily_report_terraform_test_count_test\.rb},
      invocations,
      "`make validate-all` never invoked `ruby .../terraform/tests/daily_report_terraform_test_count_test.rb`.\n" \
      "ruby invocations actually made:\n#{invocations.empty? ? '(none)' : invocations}"
    )
  end

  private

  def capture_ruby_invocations_from_make_validate_all
    Dir.mktmpdir('eks-gitops-platform-validate-all-wiring-') do |scratch|
      stub_bin = File.join(scratch, 'bin')
      FileUtils.mkdir_p(stub_bin)
      ruby_log = File.join(scratch, 'ruby-invocations.log')
      FileUtils.touch(ruby_log)

      write_noop_stub(File.join(stub_bin, 'terraform'))
      write_noop_stub(File.join(stub_bin, 'helm'))
      write_logging_ruby_stub(File.join(stub_bin, 'ruby'), ruby_log)

      env = { 'PATH' => "#{stub_bin}:#{ENV.fetch('PATH')}" }
      out, status = Open3.capture2e(env, 'make', 'validate-all', chdir: REPO_ROOT)

      assert status.success?, "stubbed `make validate-all` was expected to succeed, but failed:\n#{out}"

      File.read(ruby_log)
    end
  end

  def write_noop_stub(path)
    File.write(path, "#!/bin/sh\nexit 0\n")
    FileUtils.chmod(0o755, path)
  end

  def write_logging_ruby_stub(path, log_path)
    File.write(path, <<~SH)
      #!/bin/sh
      echo "$@" >> #{log_path}
      exit 0
    SH
    FileUtils.chmod(0o755, path)
  end
end
