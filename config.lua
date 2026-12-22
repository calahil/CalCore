local CC, L, V, P, G = unpack(select(2, ...))

function CC:ConfigBuilder(modProperName, config, parent)
    local modname = string.lower(modProperName)
    local additonalConfig = config or {}
    local parentMod = parent or nil

    if parentMod == nil then
        CC.options.args[modname] = {
            type = "group",
            name = format(L["%s Module"], modProperName),
            args = {
                enable = {
                    order = 0,
                    type = "toggle",
                    name = format(L["Enable %s Module"], modProperName),
                    get = function(info)
                        return CC.db.profile[modname][info[#info]]
                    end,
                    set = function(info, value)
                        CC.db.profile[modname][info[#info]] = value
                        if value then
                            CC:EnableModule(modname)
                        else
                            CC:DisableModule(modname)
                        end
                    end
                },
            }
        }
        for k, v in pairs(additonalConfig) do
            CC.options.args[modname].args[k] = (type(v) == "function") and v() or v
        end
    else
         CC.options.args[parentMod].args[modname] = {
            type = "group",
            name = format(L["%s Module"], modProperName),
            args = {
                enable = {
                    order = 0,
                    type = "toggle",
                    name = format(L["Enable %s Module"], modProperName),
                    get = function(info)
                        return CC.db.profile[modname][info[#info]]
                    end,
                    set = function(info, value)
                        CC.db.profile[modname][info[#info]] = value
                        if value then
                            CC:EnableModule(modname)
                        else
                            CC:DisableModule(modname)
                        end
                    end
                },
            }
        }
        for k, v in pairs(additonalConfig) do
            CC.options.args[parentMod].args[modname].args[k] = (type(v) == "function") and v() or v
        end
    end
end
