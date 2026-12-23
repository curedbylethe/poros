_poros() {
    local words=''
    if (( COMP_CWORD == 1 )); then
        words='add show hide clear list put remove status quit help --help --version'
    elif [[ ${COMP_WORDS[1]} == put ]]; then
        case ${COMP_WORDS[COMP_CWORD-1]} in
            --to|--as-dir) COMPREPLY=(); return ;;
            *) words='--all --to --as-dir' ;;
        esac
    elif (( COMP_CWORD == 2 )); then
        case ${COMP_WORDS[1]} in
            list) words='--json --numbered' ;;
            status) words='--json' ;;
            add) words='-- --stdin0 --stdin' ;;
        esac
    elif (( COMP_CWORD == 3 )) && [[ ${COMP_WORDS[1]} == add && ${COMP_WORDS[2]} == --stdin ]]; then
        words='--name'
    fi
    COMPREPLY=( $(compgen -W "$words" -- "${COMP_WORDS[COMP_CWORD]}") )
}
complete -o default -F _poros poros
