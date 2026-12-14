require "autoproj/cli/base"
module Autoproj
    module CLI
        class Reconfigure < Base
            def run(args, options = Hash.new)
                ws.setup
                ws.config.reconfigure!
                options.each do |k, v|
                    ws.config.set k, v, true
                end
                ws.load_package_sets
                ws.setup_all_package_directories
                ws.finalize_package_setup
                reconfigure_python
                ws.config.save
            end

            # The python options are only declared when python is needed (by a
            # package, an osdep or a package set). Ask them again if python has
            # been configured before
            def reconfigure_python
                return unless ws.config.has_value_for?("USE_PYTHON")

                require "autoproj/python"
                Autoproj::Python.setup_python_configuration_options(ws: ws)
            end
        end
    end
end
