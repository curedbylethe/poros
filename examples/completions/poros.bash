_poros() {
    local words=''
    if (( COMP_CWORD == 1 )); then
        words='add show hide clear list put remove status quit help --help --version'
    elif (( COMP_CWORD == 2 )); then
        case ${COMP_WORDS[1]} in
            list) words='--json --numbered' ;;
            status) words='--json' ;;
            put) words='--all --to' ;;
            add) words='-- --stdin0' ;;
        esac
    fi
    COMPREPLY=( $(compgen -W "$words" -- "${COMP_WORDS[COMP_CWORD]}") )
}
complete -o default -F _poros poros
