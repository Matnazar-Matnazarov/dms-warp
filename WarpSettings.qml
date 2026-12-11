import QtQuick
import qs.Common
import qs.Modules.Plugins
import qs.Widgets

PluginSettings {
    id: root
    pluginId: "dmsWarp"

    ToggleSetting {
        settingKey: "showLabel"
        label: "Show “WARP” next to the icon"
        defaultValue: false
    }
    ToggleSetting {
        settingKey: "hideWhenDisconnected"
        label: "Hide from the bar while disconnected"
        description: "The Control Center tile stays available."
        defaultValue: false
    }
    StringSetting {
        settingKey: "cliPath"
        label: "warp-cli path"
        placeholder: "warp-cli"
        defaultValue: ""
    }
}
