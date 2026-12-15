complete -c poros -f
complete -c poros -n 'test (count (commandline -opc)) -eq 1' -a 'add show hide clear list remove status quit help' -l help -l version
complete -c poros -n '__fish_seen_subcommand_from list status' -l json
complete -c poros -n '__fish_seen_subcommand_from add; and test (count (commandline -opc)) -eq 2' -l stdin0 -a '--'
complete -c poros -n '__fish_seen_subcommand_from add; and not contains -- --stdin0 (commandline -opc)' -F
