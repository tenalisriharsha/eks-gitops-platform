#!/usr/bin/env ruby
# Regression test for issue #6: every terraform/**/.terraform.lock.hcl only
# records a provider `h1:` package hash for the single platform it happened
# to be generated on. `terraform init` only ever adds the hash for the
# platform it is currently running on, so on any other platform (e.g.
# linux_amd64 in CI, if the file was generated on a developer's darwin_arm64
# machine) init has to add a new hash and dirties the tree.
#
# This runs the real `terraform providers lock` command -- the tool's own
# way of asking "does the lock file already cover these platforms?" -- for
# linux_amd64, darwin_arm64 and darwin_amd64 against a throwaway copy of
# each lock file's directory, and asserts the lock file comes back
# byte-for-byte unchanged. Any diff means at least one of those platforms
# was missing from the committed file, i.e. `terraform init` would have
# dirtied the tree on that platform. It therefore needs network access to
# the Terraform provider registry, like terraform/tests/required_version_test.rb.
require 'minitest/autorun'
require 'open3'
require 'tmpdir'
require 'fileutils'

REPO_ROOT = File.expand_path('../..', __dir__)
TERRAFORM_SRC = File.join(REPO_ROOT, 'terraform')
REQUIRED_PLATFORMS = %w[linux_amd64 darwin_arm64 darwin_amd64].freeze

class LockfilePlatformHashesTest < Minitest::Test
  def test_vpc_module_lock_file_covers_all_required_platforms
    assert_lock_file_already_covers_required_platforms('modules/vpc')
  end

  def test_eks_module_lock_file_covers_all_required_platforms
    assert_lock_file_already_covers_required_platforms('modules/eks')
  end

  def test_irsa_module_lock_file_covers_all_required_platforms
    assert_lock_file_already_covers_required_platforms('modules/irsa')
  end

  def test_dev_environment_lock_file_covers_all_required_platforms
    assert_lock_file_already_covers_required_platforms('environments/dev')
  end

  private

  # Copies the whole terraform/ tree (so relative module sources like
  # ../../modules/vpc still resolve) into a scratch dir and asks real
  # Terraform to reconcile `relative_dir`'s lock file against
  # REQUIRED_PLATFORMS. If the committed lock file already has every
  # platform's hash, this is a no-op; if not, Terraform rewrites the file,
  # which is exactly the dirtying `terraform init` would do on a platform
  # whose hash was missing.
  def assert_lock_file_already_covers_required_platforms(relative_dir)
    Dir.mktmpdir('eks-gitops-platform-lockfile-platforms-') do |scratch|
      terraform_copy = File.join(scratch, 'terraform')
      FileUtils.cp_r(TERRAFORM_SRC, terraform_copy)

      dir = File.join(terraform_copy, relative_dir)
      lock_path = File.join(dir, '.terraform.lock.hcl')
      original_lock = File.read(lock_path)

      platform_args = REQUIRED_PLATFORMS.map { |platform| "-platform=#{platform}" }
      out, status = Open3.capture2e('terraform', 'providers', 'lock', *platform_args, chdir: dir)
      assert status.success?, <<~MSG
        `terraform providers lock #{platform_args.join(' ')}` failed for #{relative_dir}:

        #{out}
      MSG

      updated_lock = File.read(lock_path)
      assert_equal original_lock, updated_lock, <<~MSG
        terraform/#{relative_dir}/.terraform.lock.hcl does not carry provider hashes
        for all of #{REQUIRED_PLATFORMS.join(', ')}. Running
        `terraform providers lock #{platform_args.join(' ')}` against the committed
        file added hashes that were missing, which means a plain `terraform init`
        on a platform whose hash isn't in the file (e.g. linux_amd64 in CI) would
        add one and dirty the tree:

        #{out}
      MSG
    end
  end
end
