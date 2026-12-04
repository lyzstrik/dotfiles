-- Form-Factor Profile: Laptop
hl.monitor({
    output   = "eDP-1",
    mode     = "preferred",
    position = "auto",
    scale    = 1.25,
})

hl.config({
    input = {
        touchpad = {
            natural_scroll        = true,
            ["tap-to-click"]      = true,
            disable_while_typing  = true,
        },
    },
})
