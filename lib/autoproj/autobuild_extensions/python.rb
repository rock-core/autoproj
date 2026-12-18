# frozen_string_literal: true

module Autoproj
    module AutobuildExtensions
        # Extension for Autobuild::Python
        module Python
            def activate_python
                Autoproj::Python.setup_python_configuration_options(ws: ws)
                Autoproj::Python.assert_python_activated(ws: ws)
            end

            def update_environment
                activate_python
                super
            end

            # Directory the package's python modules get installed to
            #
            # Derived from the configured python version instead of running
            # python: with the venv enabled, the environment is set up before
            # 'autoproj osdeps' creates the venv
            def python_path
                version = ws.config.get("python_version")
                File.join(prefix, "lib", "python#{version}", "site-packages")
            end
        end
    end
end
