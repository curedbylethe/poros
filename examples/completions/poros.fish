complete -c poros -f
complete -c poros -n 'test (count (commandline -opc)) -eq 1' -a 'add show hide clear list put remove status quit help' -l help -l version
complete -c poros -n '__fish_seen_subcommand_from list status' -l json
complete -c poros -n '__fish_seen_subcommand_from list' -l numbered
complete -c poros -n '__fish_seen_subcommand_from put' -l all
complete -c poros -n '__fish_seen_subcommand_from put' -l to -x -a '(__fish_complete_directories)'
complete -c poros -n '__fish_seen_subcommand_from put' -l as-dir -x
complete -c poros -n '__fish_seen_subcommand_from add; and test (count (commandline -opc)) -eq 2' -l stdin0 -l stdin -a '--'
complete -c poros -n '__fish_seen_subcommand_from add; and contains -- --stdin (commandline -opc)' -l name -x
complete -c poros -n '__fish_seen_subcommand_from add; and not contains -- --stdin0 (commandline -opc); and not contains -- --stdin (commandline -opc)' -F
