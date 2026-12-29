function claude --description 'Launch Claude Code on the saved Claude route'
    # claude-launch reads the route setting at every launch, so a shell that started before the
    # proxy variables were published can't silently use another credential. `command claude`
    # runs the raw binary.
    command claude-launch $argv
end
