require "autoproj/test"

module Autoproj
    module PackageManagers
        describe BundlerManager do
            describe ".run_bundler" do
                it "defaults to the workspace's shim if program['bundler'] is not initialized" do
                    Autobuild.programs["bundle"] = nil
                    ws = flexmock(dot_autoproj_dir: "/some/path")
                    ws.should_receive(:run)
                      .with(any, any, "/some/path/bin/bundle", "some", "program")
                      .with_any_kw_args
                      .with_block
                      .once
                    BundlerManager.run_bundler(ws, "some", "program",
                                               bundler_version: nil,
                                               gem_home: "/gem/home",
                                               gemfile: "/gem/path/Gemfile")
                end
            end

            describe ".apply_build_config" do
                before do
                    @ws = ws_create
                    @bundler_manager = BundlerManager.new(@ws)
                    @bundler_manager.initialize_environment
                end

                def run_bundler_config
                    gemfile = "#{@ws.prefix_dir}/gems/Gemfile"
                    `BUNDLE_GEMFILE=#{gemfile} BUNDLE_LOCKFILE=#{gemfile}.lock bundle config`
                        .split("\n")
                end

                it "adds build configurations" do
                    BundlerManager.configure_build_for("testgem", "--some=config", ws: @ws)
                    BundlerManager.apply_build_config(@ws)

                    lines = run_bundler_config.each_cons(2).find do |a, b|
                        a =~ /build.testgem/
                    end
                    assert_match(/Set for your local app.*: "--some=config"/,
                                 lines[1])
                end
                it "updates existing build configurations" do
                    BundlerManager.configure_build_for("testgem", "--some=config", ws: @ws)
                    BundlerManager.apply_build_config(@ws)
                    BundlerManager.configure_build_for("testgem", "--some=other", ws: @ws)
                    BundlerManager.apply_build_config(@ws)

                    lines = run_bundler_config.each_cons(2).find do |a, b|
                        a =~ /build.testgem/
                    end
                    assert_match(/Set for your local app.*: "--some=other"/,
                                 lines[1])
                end
                it "removes obsolete build configurations" do
                    BundlerManager.configure_build_for("testgem", "--some=config", ws: @ws)
                    BundlerManager.apply_build_config(@ws)
                    BundlerManager.remove_build_configuration_for("testgem", ws: @ws)
                    BundlerManager.apply_build_config(@ws)

                    lines = run_bundler_config.each_cons(2).find do |a, b|
                        a =~ /build.testgem/
                    end
                    refute lines
                end
                it "appends to existing build configuration with add_build_configuration_for" do
                    BundlerManager.configure_build_for("testgem", "--some=config", ws: @ws)
                    BundlerManager.apply_build_config(@ws)
                    BundlerManager.add_build_configuration_for("testgem", "--some=other", ws: @ws)
                    BundlerManager.apply_build_config(@ws)

                    lines = run_bundler_config.each_cons(2).find do |a, b|
                        a =~ /build.testgem/
                    end
                    assert_match(/Set for your local app.*: "--some=config --some=other"/,
                                 lines[1])
                end
            end

            describe "#update_env_rubylib" do
                before do
                    @ws = ws_create
                    @bundler_manager = BundlerManager.new(@ws)
                end

                it "adds bundle paths that are already in the inherited RUBYLIB" do
                    @ws.env.original_env["RUBYLIB"] = "/bundle/a"
                    @ws.env.inherit "RUBYLIB"
                    @bundler_manager.update_env_rubylib(["/bundle/a", "/bundle/b"], [])
                    assert_equal ["/bundle/b", "/bundle/a"],
                                 @ws.env.value("RUBYLIB", inheritance_mode: :ignore)
                end

                it "skips system paths and paths it already added" do
                    @ws.env.add_path "RUBYLIB", "/bundle/a"
                    @bundler_manager.update_env_rubylib(
                        ["/bundle/a", "/system", "/bundle/b"], ["/system"]
                    )
                    assert_equal ["/bundle/b", "/bundle/a"],
                                 @ws.env.value("RUBYLIB", inheritance_mode: :ignore)
                end
            end

            describe "#initialize_environment" do
                before do
                    @ws = ws_create
                    @bundler_manager = BundlerManager.new(@ws)
                    @cache_dir = make_tmpdir
                    @vendor_cache_path =
                        File.join(@ws.prefix_dir, "gems", "vendor", "cache")
                end

                describe "cache setup" do
                    it "symlinks the cache dir to vendor/cache if cache_dir is set" do
                        @bundler_manager.cache_dir = @cache_dir
                        @bundler_manager.initialize_environment

                        assert_equal @cache_dir, File.readlink(@vendor_cache_path)
                    end

                    it "copies the cache dir to vendor/cache if the source is read-only" do
                        FileUtils.touch File.join(@cache_dir, "somegem.gem")
                        FileUtils.chmod 0o500, @cache_dir
                        @bundler_manager.cache_dir = @cache_dir
                        @bundler_manager.initialize_environment

                        assert File.directory?(@vendor_cache_path)
                        assert File.file?(File.join(@vendor_cache_path, "somegem.gem"))
                    end

                    it "copies new gems to an existing vendor/cache" do
                        FileUtils.touch File.join(@cache_dir, "somegem.gem")
                        FileUtils.chmod 0o500, @cache_dir
                        FileUtils.mkdir_p File.join(@vendor_cache_path)
                        @bundler_manager.cache_dir = @cache_dir
                        @bundler_manager.initialize_environment

                        assert File.file?(File.join(@vendor_cache_path, "somegem.gem"))
                    end

                    it "skips gems that have the same name" do
                        FileUtils.touch File.join(@cache_dir, "somegem.gem")
                        FileUtils.chmod 0o500, @cache_dir
                        FileUtils.mkdir_p File.join(@vendor_cache_path)
                        FileUtils.touch File.join(@vendor_cache_path, "somegem.gem")
                        flexmock(FileUtils).should_receive(:cp).never
                        @bundler_manager.cache_dir = @cache_dir
                        @bundler_manager.initialize_environment
                    end

                    it "updates an existing symlink to the copied directory" do
                        FileUtils.mkdir_p File.dirname(@vendor_cache_path)
                        FileUtils.ln_s "/some/path", @vendor_cache_path
                        FileUtils.touch File.join(@cache_dir, "somegem.gem")
                        FileUtils.chmod 0o500, @cache_dir

                        @bundler_manager.cache_dir = @cache_dir
                        @bundler_manager.initialize_environment

                        assert File.directory?(@vendor_cache_path)
                        assert File.file?(File.join(@vendor_cache_path, "somegem.gem"))
                    end

                    it "updates an existing symlink to the current cache" do
                        @bundler_manager.cache_dir = @cache_dir
                        FileUtils.mkdir_p File.dirname(@vendor_cache_path)
                        FileUtils.ln_s "/some/path", @vendor_cache_path
                        @bundler_manager.initialize_environment

                        assert_equal @cache_dir, File.readlink(@vendor_cache_path)
                    end

                    it "skips an existing directory" do
                        @bundler_manager.cache_dir = @cache_dir
                        FileUtils.mkdir_p @vendor_cache_path
                        flexmock(Autoproj).should_receive(:warn).once
                                          .with(/cannot use #{@cache_dir}/)
                        @bundler_manager.initialize_environment

                        assert File.directory?(@vendor_cache_path)
                    end
                end
            end
        end
    end
end
