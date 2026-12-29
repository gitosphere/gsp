#!/bin/bash

__gsp_cursor_index_in_current_word() {
    local remaining="${COMP_LINE}"

    local word
    for word in "${COMP_WORDS[@]::COMP_CWORD}"; do
        remaining="${remaining##*([[:space:]])"${word}"*([[:space:]])}"
    done

    local -ir index="$((COMP_POINT - ${#COMP_LINE} + ${#remaining}))"
    if [[ "${index}" -le 0 ]]; then
        printf 0
    else
        printf %s "${index}"
    fi
}

# positional arguments:
#
# - 1: the current (sub)command's count of positional arguments
#
# required variables:
#
# - repeating_flags: the repeating flags that the current (sub)command can accept
# - non_repeating_flags: the non-repeating flags that the current (sub)command can accept
# - repeating_options: the repeating options that the current (sub)command can accept
# - non_repeating_options: the non-repeating options that the current (sub)command can accept
# - positional_number: value ignored
# - unparsed_words: unparsed words from the current command line
#
# modified variables:
#
# - non_repeating_flags: remove flags for this (sub)command that are already on the command line
# - non_repeating_options: remove options for this (sub)command that are already on the command line
# - positional_number: set to the current positional number
# - unparsed_words: remove all flags, options, and option values for this (sub)command
__gsp_offer_flags_options() {
    local -ir positional_count="${1}"
    positional_number=0

    local was_flag_option_terminator_seen=false
    local is_parsing_option_value=false

    local -ar unparsed_word_indices=("${!unparsed_words[@]}")
    local -i word_index
    for word_index in "${unparsed_word_indices[@]}"; do
        if "${is_parsing_option_value}"; then
            # This word is an option value:
            # Reset marker for next word iff not currently the last word
            [[ "${word_index}" -ne "${unparsed_word_indices[${#unparsed_word_indices[@]} - 1]}" ]] && is_parsing_option_value=false
            unset "unparsed_words[${word_index}]"
            # Do not process this word as a flag or an option
            continue
        fi

        local word="${unparsed_words["${word_index}"]}"
        if ! "${was_flag_option_terminator_seen}"; then
            case "${word}" in
            --)
                unset "unparsed_words[${word_index}]"
                # by itself -- is a flag/option terminator, but if it is the last word, it is the start of a completion
                if [[ "${word_index}" -ne "${unparsed_word_indices[${#unparsed_word_indices[@]} - 1]}" ]]; then
                    was_flag_option_terminator_seen=true
                fi
                continue
                ;;
            -*)
                # ${word} is a flag or an option
                # If ${word} is an option, mark that the next word to be parsed is an option value
                local option
                for option in "${repeating_options[@]}" "${non_repeating_options[@]}"; do
                    [[ "${word}" = "${option}" ]] && is_parsing_option_value=true && break
                done

                # Remove ${word} from ${non_repeating_flags} or ${non_repeating_options} so it isn't offered again
                local not_found=true
                local -i index
                for index in "${!non_repeating_flags[@]}"; do
                    if [[ "${non_repeating_flags[${index}]}" = "${word}" ]]; then
                        unset "non_repeating_flags[${index}]"
                        non_repeating_flags=("${non_repeating_flags[@]}")
                        not_found=false
                        break
                    fi
                done
                if "${not_found}"; then
                    for index in "${!non_repeating_flags[@]}"; do
                        if [[ "${non_repeating_flags[${index}]}" = "${word}" ]]; then
                            unset "non_repeating_flags[${index}]"
                            non_repeating_flags=("${non_repeating_flags[@]}")
                            break
                        fi
                    done
                fi
                unset "unparsed_words[${word_index}]"
                continue
                ;;
            esac
        fi

        # ${word} is neither a flag, nor an option, nor an option value
        if [[ "${positional_number}" -lt "${positional_count}" || "${positional_count}" -lt 0 ]]; then
            # ${word} is a positional
            ((positional_number++))
            unset "unparsed_words[${word_index}]"
        else
            if [[ -z "${word}" ]]; then
                # Could be completing a flag, option, or subcommand
                positional_number=-1
            else
                # ${word} is a subcommand or invalid, so stop processing this (sub)command
                positional_number=-2
            fi
            break
        fi
    done

    unparsed_words=("${unparsed_words[@]}")

    if\
        ! "${was_flag_option_terminator_seen}"\
        && ! "${is_parsing_option_value}"\
        && [[ ("${cur}" = -* && "${positional_number}" -ge 0) || "${positional_number}" -eq -1 ]]
    then
        COMPREPLY+=($(compgen -W "${repeating_flags[*]} ${non_repeating_flags[*]} ${repeating_options[*]} ${non_repeating_options[*]}" -- "${cur}"))
    fi
}

__gsp_add_completions() {
    local completion
    while IFS='' read -r completion; do
        COMPREPLY+=("${completion}")
    done < <(IFS=$'\n' compgen "${@}" -- "${cur}")
}

__gsp_custom_complete() {
    if [[ -n "${cur}" || -z ${COMP_WORDS[${COMP_CWORD}]} || "${COMP_LINE:${COMP_POINT}:1}" != ' ' ]]; then
        local -ar words=("${COMP_WORDS[@]}")
    else
        local -ar words=("${COMP_WORDS[@]::${COMP_CWORD}}" '' "${COMP_WORDS[@]:${COMP_CWORD}}")
    fi

    "${COMP_WORDS[0]}" "${@}" "${words[@]}"
}

_gsp() {
    local state
    state="$(shopt -p;shopt -po)"
    trap "${state//$'\n'/;}" RETURN
    shopt -s extglob
    set +o history +o posix

    local -xr SAP_SHELL=bash
    local -x SAP_SHELL_VERSION
    SAP_SHELL_VERSION="$(IFS='.';printf %s "${BASH_VERSINFO[*]}")"
    local -r SAP_SHELL_VERSION

    local -r cur="${2}"
    local -r prev="${3}"

    local -i positional_number
    local -a unparsed_words=("${COMP_WORDS[@]:1:${COMP_CWORD}}")

    local -a repeating_flags=()
    local -a non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    local -a repeating_options=()
    local -a non_repeating_options=(--profile --timeout-seconds --session-store)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    esac

    # Offer subcommand / subcommand argument completions
    local -r subcommand="${unparsed_words[0]}"
    unset 'unparsed_words[0]'
    unparsed_words=("${unparsed_words[@]}")
    case "${subcommand}" in
    auth|org|member|repo|space|traffic|quota|invite|access|audit|issue|pr|milestone|ruleset|mention|lsp|events|notifications|notify|completion|help)
        # Offer subcommand argument completions
        "_gsp_${subcommand}"
        ;;
    *)
        # Offer subcommand completions
        COMPREPLY+=($(compgen -W 'auth org member repo space traffic quota invite access audit issue pr milestone ruleset mention lsp events notifications notify completion help' -- "${cur}"))
        ;;
    esac
}

_gsp_auth() {
    repeating_flags=()
    non_repeating_flags=(--version -h --help)
    repeating_options=()
    non_repeating_options=()
    __gsp_offer_flags_options 0

    # Offer subcommand / subcommand argument completions
    local -r subcommand="${unparsed_words[0]}"
    unset 'unparsed_words[0]'
    unparsed_words=("${unparsed_words[@]}")
    case "${subcommand}" in
    login|status|logout|use|id-token)
        # Offer subcommand argument completions
        "_gsp_auth_${subcommand}"
        ;;
    *)
        # Offer subcommand completions
        COMPREPLY+=($(compgen -W 'login status logout use id-token' -- "${cur}"))
        ;;
    esac
}

_gsp_auth_login() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --no-browser --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --pds --callback-port --permission-set)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--pds')
        return
        ;;
    '--callback-port')
        return
        ;;
    '--permission-set')
        return
        ;;
    esac
}

_gsp_auth_status() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    esac
}

_gsp_auth_logout() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    esac
}

_gsp_auth_use() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    esac
}

_gsp_auth_id-token() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --audience -R --repo --lifetime --output)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--audience')
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--lifetime')
        return
        ;;
    '--output')
        return
        ;;
    esac
}

_gsp_org() {
    repeating_flags=()
    non_repeating_flags=(--version -h --help)
    repeating_options=()
    non_repeating_options=()
    __gsp_offer_flags_options 0

    # Offer subcommand / subcommand argument completions
    local -r subcommand="${unparsed_words[0]}"
    unset 'unparsed_words[0]'
    unparsed_words=("${unparsed_words[@]}")
    case "${subcommand}" in
    create|get|list|syncer)
        # Offer subcommand argument completions
        "_gsp_org_${subcommand}"
        ;;
    *)
        # Offer subcommand completions
        COMPREPLY+=($(compgen -W 'create get list syncer' -- "${cur}"))
        ;;
    esac
}

_gsp_org_create() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --idempotency-key --name)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--idempotency-key')
        return
        ;;
    '--name')
        return
        ;;
    esac
}

_gsp_org_get() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --organization --organization-id)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--organization')
        return
        ;;
    '--organization-id')
        return
        ;;
    esac
}

_gsp_org_list() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --no-pager --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --skip --max-count)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--skip')
        return
        ;;
    '--max-count')
        return
        ;;
    esac
}

_gsp_org_syncer() {
    repeating_flags=()
    non_repeating_flags=(--version -h --help)
    repeating_options=()
    non_repeating_options=()
    __gsp_offer_flags_options 0

    # Offer subcommand / subcommand argument completions
    local -r subcommand="${unparsed_words[0]}"
    unset 'unparsed_words[0]'
    unparsed_words=("${unparsed_words[@]}")
    case "${subcommand}" in
    register|remove|status)
        # Offer subcommand argument completions
        "_gsp_org_syncer_${subcommand}"
        ;;
    *)
        # Offer subcommand completions
        COMPREPLY+=($(compgen -W 'register remove status' -- "${cur}"))
        ;;
    esac
}

_gsp_org_syncer_register() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --no-browser --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --organization --organization-id --idempotency-key --account)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--organization')
        return
        ;;
    '--organization-id')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    '--account')
        return
        ;;
    esac
}

_gsp_org_syncer_remove() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --yes --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --organization --organization-id --idempotency-key)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--organization')
        return
        ;;
    '--organization-id')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    esac
}

_gsp_org_syncer_status() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --organization --organization-id --request-id)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--organization')
        return
        ;;
    '--organization-id')
        return
        ;;
    '--request-id')
        return
        ;;
    esac
}

_gsp_member() {
    repeating_flags=()
    non_repeating_flags=(--version -h --help)
    repeating_options=()
    non_repeating_options=()
    __gsp_offer_flags_options 0

    # Offer subcommand / subcommand argument completions
    local -r subcommand="${unparsed_words[0]}"
    unset 'unparsed_words[0]'
    unparsed_words=("${unparsed_words[@]}")
    case "${subcommand}" in
    add|list|update|remove)
        # Offer subcommand argument completions
        "_gsp_member_${subcommand}"
        ;;
    *)
        # Offer subcommand completions
        COMPREPLY+=($(compgen -W 'add list update remove' -- "${cur}"))
        ;;
    esac
}

_gsp_member_add() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --organization --organization-id -R --repo --idempotency-key --account --role)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--organization')
        return
        ;;
    '--organization-id')
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    '--account')
        return
        ;;
    '--role')
        return
        ;;
    esac
}

_gsp_member_list() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --no-pager --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --organization --organization-id -R --repo --skip --max-count)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--organization')
        return
        ;;
    '--organization-id')
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--skip')
        return
        ;;
    '--max-count')
        return
        ;;
    esac
}

_gsp_member_update() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --organization --organization-id -R --repo --idempotency-key --account --role)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--organization')
        return
        ;;
    '--organization-id')
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    '--account')
        return
        ;;
    '--role')
        return
        ;;
    esac
}

_gsp_member_remove() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --yes --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --organization --organization-id -R --repo --idempotency-key --account)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--organization')
        return
        ;;
    '--organization-id')
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    '--account')
        return
        ;;
    esac
}

_gsp_repo() {
    repeating_flags=()
    non_repeating_flags=(--version -h --help)
    repeating_options=()
    non_repeating_options=()
    __gsp_offer_flags_options 0

    # Offer subcommand / subcommand argument completions
    local -r subcommand="${unparsed_words[0]}"
    unset 'unparsed_words[0]'
    unparsed_words=("${unparsed_words[@]}")
    case "${subcommand}" in
    create|view|list|search|deactivate|reactivate|clone|remote|tree|blob|diff|repair-space-policy)
        # Offer subcommand argument completions
        "_gsp_repo_${subcommand}"
        ;;
    *)
        # Offer subcommand completions
        COMPREPLY+=($(compgen -W 'create view list search deactivate reactivate clone remote tree blob diff repair-space-policy' -- "${cur}"))
        ;;
    esac
}

_gsp_repo_create() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --public --internal --private --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --idempotency-key)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--idempotency-key')
        return
        ;;
    esac
}

_gsp_repo_view() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    esac
}

_gsp_repo_list() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --no-pager --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --skip --max-count)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--skip')
        return
        ;;
    '--max-count')
        return
        ;;
    esac
}

_gsp_repo_search() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --no-pager --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --skip --max-count)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--skip')
        return
        ;;
    '--max-count')
        return
        ;;
    esac
}

_gsp_repo_deactivate() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --yes --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --idempotency-key)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--idempotency-key')
        return
        ;;
    esac
}

_gsp_repo_reactivate() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --idempotency-key)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--idempotency-key')
        return
        ;;
    esac
}

_gsp_repo_clone() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store)
    __gsp_offer_flags_options 2

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    esac
}

_gsp_repo_remote() {
    repeating_flags=()
    non_repeating_flags=(--version -h --help)
    repeating_options=()
    non_repeating_options=()
    __gsp_offer_flags_options 0

    # Offer subcommand / subcommand argument completions
    local -r subcommand="${unparsed_words[0]}"
    unset 'unparsed_words[0]'
    unparsed_words=("${unparsed_words[@]}")
    case "${subcommand}" in
    set)
        # Offer subcommand argument completions
        "_gsp_repo_remote_${subcommand}"
        ;;
    *)
        # Offer subcommand completions
        COMPREPLY+=($(compgen -W 'set' -- "${cur}"))
        ;;
    esac
}

_gsp_repo_remote_set() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --force --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --remote)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--remote')
        return
        ;;
    esac
}

_gsp_repo_tree() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --ref --path)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--ref')
        return
        ;;
    '--path')
        return
        ;;
    esac
}

_gsp_repo_blob() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --no-pager --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --ref --color)
    __gsp_offer_flags_options 2

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--ref')
        return
        ;;
    '--color')
        return
        ;;
    esac
}

_gsp_repo_diff() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --no-pager --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --color)
    __gsp_offer_flags_options 2

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--color')
        return
        ;;
    esac
}

_gsp_repo_repair-space-policy() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    esac
}

_gsp_space() {
    repeating_flags=()
    non_repeating_flags=(--version -h --help)
    repeating_options=()
    non_repeating_options=()
    __gsp_offer_flags_options 0

    # Offer subcommand / subcommand argument completions
    local -r subcommand="${unparsed_words[0]}"
    unset 'unparsed_words[0]'
    unparsed_words=("${unparsed_words[@]}")
    case "${subcommand}" in
    member|delete)
        # Offer subcommand argument completions
        "_gsp_space_${subcommand}"
        ;;
    *)
        # Offer subcommand completions
        COMPREPLY+=($(compgen -W 'member delete' -- "${cur}"))
        ;;
    esac
}

_gsp_space_member() {
    repeating_flags=()
    non_repeating_flags=(--version -h --help)
    repeating_options=()
    non_repeating_options=()
    __gsp_offer_flags_options 0

    # Offer subcommand / subcommand argument completions
    local -r subcommand="${unparsed_words[0]}"
    unset 'unparsed_words[0]'
    unparsed_words=("${unparsed_words[@]}")
    case "${subcommand}" in
    put|add|list)
        # Offer subcommand argument completions
        "_gsp_space_member_${subcommand}"
        ;;
    *)
        # Offer subcommand completions
        COMPREPLY+=($(compgen -W 'put add list' -- "${cur}"))
        ;;
    esac
}

_gsp_space_member_put() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --yes --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --space --account --read --write)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--space')
        return
        ;;
    '--account')
        return
        ;;
    '--read')
        return
        ;;
    '--write')
        return
        ;;
    esac
}

_gsp_space_member_add() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --yes --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --space --account)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--space')
        return
        ;;
    '--account')
        return
        ;;
    esac
}

_gsp_space_member_list() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --no-pager --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --space --skip --max-count)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--space')
        return
        ;;
    '--skip')
        return
        ;;
    '--max-count')
        return
        ;;
    esac
}

_gsp_space_delete() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --yes --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --space --verification-space)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--space')
        return
        ;;
    '--verification-space')
        return
        ;;
    esac
}

_gsp_traffic() {
    repeating_flags=()
    non_repeating_flags=(--version -h --help)
    repeating_options=()
    non_repeating_options=()
    __gsp_offer_flags_options 0

    # Offer subcommand / subcommand argument completions
    local -r subcommand="${unparsed_words[0]}"
    unset 'unparsed_words[0]'
    unparsed_words=("${unparsed_words[@]}")
    case "${subcommand}" in
    status|pause|resume)
        # Offer subcommand argument completions
        "_gsp_traffic_${subcommand}"
        ;;
    *)
        # Offer subcommand completions
        COMPREPLY+=($(compgen -W 'status pause resume' -- "${cur}"))
        ;;
    esac
}

_gsp_traffic_status() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    esac
}

_gsp_traffic_pause() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=(--target)
    non_repeating_options=(--profile --timeout-seconds --session-store --idempotency-key)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--idempotency-key')
        return
        ;;
    '--target')
        return
        ;;
    esac
}

_gsp_traffic_resume() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=(--target)
    non_repeating_options=(--profile --timeout-seconds --session-store --idempotency-key)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--idempotency-key')
        return
        ;;
    '--target')
        return
        ;;
    esac
}

_gsp_quota() {
    repeating_flags=()
    non_repeating_flags=(--version -h --help)
    repeating_options=()
    non_repeating_options=()
    __gsp_offer_flags_options 0

    # Offer subcommand / subcommand argument completions
    local -r subcommand="${unparsed_words[0]}"
    unset 'unparsed_words[0]'
    unparsed_words=("${unparsed_words[@]}")
    case "${subcommand}" in
    usage|show|list|set|reset|reconcile)
        # Offer subcommand argument completions
        "_gsp_quota_${subcommand}"
        ;;
    *)
        # Offer subcommand completions
        COMPREPLY+=($(compgen -W 'usage show list set reset reconcile' -- "${cur}"))
        ;;
    esac
}

_gsp_quota_usage() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --scope --subject)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--scope')
        return
        ;;
    '--subject')
        return
        ;;
    esac
}

_gsp_quota_show() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --scope --subject)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--scope')
        return
        ;;
    '--subject')
        return
        ;;
    esac
}

_gsp_quota_list() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --no-pager --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --skip --max-count)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--skip')
        return
        ;;
    '--max-count')
        return
        ;;
    esac
}

_gsp_quota_set() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --scope --subject --idempotency-key --repository-limit --byte-limit --push-limit --daily-create-limit)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--scope')
        return
        ;;
    '--subject')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    '--repository-limit')
        return
        ;;
    '--byte-limit')
        return
        ;;
    '--push-limit')
        return
        ;;
    '--daily-create-limit')
        return
        ;;
    esac
}

_gsp_quota_reset() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --scope --subject --idempotency-key)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--scope')
        return
        ;;
    '--subject')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    esac
}

_gsp_quota_reconcile() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --scope --subject --idempotency-key)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--scope')
        return
        ;;
    '--subject')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    esac
}

_gsp_invite() {
    repeating_flags=()
    non_repeating_flags=(--version -h --help)
    repeating_options=()
    non_repeating_options=()
    __gsp_offer_flags_options 0

    # Offer subcommand / subcommand argument completions
    local -r subcommand="${unparsed_words[0]}"
    unset 'unparsed_words[0]'
    unparsed_words=("${unparsed_words[@]}")
    case "${subcommand}" in
    create|status|list|revoke|redeem|allowance)
        # Offer subcommand argument completions
        "_gsp_invite_${subcommand}"
        ;;
    *)
        # Offer subcommand completions
        COMPREPLY+=($(compgen -W 'create status list revoke redeem allowance' -- "${cur}"))
        ;;
    esac
}

_gsp_invite_create() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --idempotency-key --max-uses --expires-in-seconds)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--idempotency-key')
        return
        ;;
    '--max-uses')
        return
        ;;
    '--expires-in-seconds')
        return
        ;;
    esac
}

_gsp_invite_status() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --did)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--did')
        return
        ;;
    esac
}

_gsp_invite_list() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --no-pager --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --skip --max-count)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--skip')
        return
        ;;
    '--max-count')
        return
        ;;
    esac
}

_gsp_invite_revoke() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --yes --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --idempotency-key)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--idempotency-key')
        return
        ;;
    esac
}

_gsp_invite_redeem() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --idempotency-key --code-file)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--idempotency-key')
        return
        ;;
    '--code-file')
        return
        ;;
    esac
}

_gsp_invite_allowance() {
    repeating_flags=()
    non_repeating_flags=(--version -h --help)
    repeating_options=()
    non_repeating_options=()
    __gsp_offer_flags_options 0

    # Offer subcommand / subcommand argument completions
    local -r subcommand="${unparsed_words[0]}"
    unset 'unparsed_words[0]'
    unparsed_words=("${unparsed_words[@]}")
    case "${subcommand}" in
    set)
        # Offer subcommand argument completions
        "_gsp_invite_allowance_${subcommand}"
        ;;
    *)
        # Offer subcommand completions
        COMPREPLY+=($(compgen -W 'set' -- "${cur}"))
        ;;
    esac
}

_gsp_invite_allowance_set() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --reset --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --idempotency-key --monthly)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--idempotency-key')
        return
        ;;
    '--monthly')
        return
        ;;
    esac
}

_gsp_access() {
    repeating_flags=()
    non_repeating_flags=(--version -h --help)
    repeating_options=()
    non_repeating_options=()
    __gsp_offer_flags_options 0

    # Offer subcommand / subcommand argument completions
    local -r subcommand="${unparsed_words[0]}"
    unset 'unparsed_words[0]'
    unparsed_words=("${unparsed_words[@]}")
    case "${subcommand}" in
    explain|status|list|grant|suspend|resume)
        # Offer subcommand argument completions
        "_gsp_access_${subcommand}"
        ;;
    *)
        # Offer subcommand completions
        COMPREPLY+=($(compgen -W 'explain status list grant suspend resume' -- "${cur}"))
        ;;
    esac
}

_gsp_access_explain() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --kind --organization --organization-id --project --project-id -R --repo --space-id --ref --collection --record-uri --account --action)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--kind')
        __gsp_add_completions -W 'organization'$'\n''project'$'\n''repository'$'\n''space'$'\n''record'
        return
        ;;
    '--organization')
        return
        ;;
    '--organization-id')
        return
        ;;
    '--project')
        return
        ;;
    '--project-id')
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--space-id')
        return
        ;;
    '--ref')
        return
        ;;
    '--collection')
        return
        ;;
    '--record-uri')
        return
        ;;
    '--account')
        return
        ;;
    '--action')
        return
        ;;
    esac
}

_gsp_access_status() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    esac
}

_gsp_access_list() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --no-pager --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --skip --max-count --invited-by)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--skip')
        return
        ;;
    '--max-count')
        return
        ;;
    '--invited-by')
        return
        ;;
    esac
}

_gsp_access_grant() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --idempotency-key)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--idempotency-key')
        return
        ;;
    esac
}

_gsp_access_suspend() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --yes --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --idempotency-key)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--idempotency-key')
        return
        ;;
    esac
}

_gsp_access_resume() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --idempotency-key)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--idempotency-key')
        return
        ;;
    esac
}

_gsp_audit() {
    repeating_flags=()
    non_repeating_flags=(--version -h --help)
    repeating_options=()
    non_repeating_options=()
    __gsp_offer_flags_options 0

    # Offer subcommand / subcommand argument completions
    local -r subcommand="${unparsed_words[0]}"
    unset 'unparsed_words[0]'
    unparsed_words=("${unparsed_words[@]}")
    case "${subcommand}" in
    list)
        # Offer subcommand argument completions
        "_gsp_audit_${subcommand}"
        ;;
    *)
        # Offer subcommand completions
        COMPREPLY+=($(compgen -W 'list' -- "${cur}"))
        ;;
    esac
}

_gsp_audit_list() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --no-pager --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --skip --max-count)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--skip')
        return
        ;;
    '--max-count')
        return
        ;;
    esac
}

_gsp_issue() {
    repeating_flags=()
    non_repeating_flags=(--version -h --help)
    repeating_options=()
    non_repeating_options=()
    __gsp_offer_flags_options 0

    # Offer subcommand / subcommand argument completions
    local -r subcommand="${unparsed_words[0]}"
    unset 'unparsed_words[0]'
    unparsed_words=("${unparsed_words[@]}")
    case "${subcommand}" in
    create|list|view|edit|close|reopen|comment|comments|edit-comment|delete-comment|delete-body|adopt-baseline|resume-mutation)
        # Offer subcommand argument completions
        "_gsp_issue_${subcommand}"
        ;;
    *)
        # Offer subcommand completions
        COMPREPLY+=($(compgen -W 'create list view edit close reopen comment comments edit-comment delete-comment delete-body adopt-baseline resume-mutation' -- "${cur}"))
        ;;
    esac
}

_gsp_issue_create() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=(--parent --milestone)
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --idempotency-key -t --title -b --body -F --body-file)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    '-t'|'--title')
        return
        ;;
    '-b'|'--body')
        return
        ;;
    '-F'|'--body-file')
        return
        ;;
    '--parent')
        return
        ;;
    '--milestone')
        return
        ;;
    esac
}

_gsp_issue_list() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --has-children --blocked --no-pager --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --skip --max-count --state --parent --related --blocking --blocked-by --milestone --search --sort --order)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--skip')
        return
        ;;
    '--max-count')
        return
        ;;
    '--state')
        __gsp_add_completions -W 'open'$'\n''closed'$'\n''all'
        return
        ;;
    '--parent')
        return
        ;;
    '--related')
        return
        ;;
    '--blocking')
        return
        ;;
    '--blocked-by')
        return
        ;;
    '--milestone')
        return
        ;;
    '--search')
        return
        ;;
    '--sort')
        __gsp_add_completions -W 'number'$'\n''created'$'\n''updated'
        return
        ;;
    '--order')
        __gsp_add_completions -W 'asc'$'\n''desc'
        return
        ;;
    esac
}

_gsp_issue_view() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    esac
}

_gsp_issue_edit() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --remove-parent --remove-milestone --dry-run --version -h --help)
    repeating_options=(--parent --add-sub-issue --remove-sub-issue --add-related --remove-related --add-blocking --remove-blocking --add-blocked-by --remove-blocked-by --milestone)
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --title -b --body -F --body-file --idempotency-key)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--title')
        return
        ;;
    '-b'|'--body')
        return
        ;;
    '-F'|'--body-file')
        return
        ;;
    '--parent')
        return
        ;;
    '--add-sub-issue')
        return
        ;;
    '--remove-sub-issue')
        return
        ;;
    '--add-related')
        return
        ;;
    '--remove-related')
        return
        ;;
    '--add-blocking')
        return
        ;;
    '--remove-blocking')
        return
        ;;
    '--add-blocked-by')
        return
        ;;
    '--remove-blocked-by')
        return
        ;;
    '--milestone')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    esac
}

_gsp_issue_close() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --idempotency-key)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    esac
}

_gsp_issue_reopen() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --idempotency-key)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    esac
}

_gsp_issue_comment() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo -b --body -F --body-file --idempotency-key)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '-b'|'--body')
        return
        ;;
    '-F'|'--body-file')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    esac
}

_gsp_issue_comments() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --no-pager --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --skip --max-count)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--skip')
        return
        ;;
    '--max-count')
        return
        ;;
    esac
}

_gsp_issue_edit-comment() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --comment -b --body -F --body-file --idempotency-key)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--comment')
        return
        ;;
    '-b'|'--body')
        return
        ;;
    '-F'|'--body-file')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    esac
}

_gsp_issue_delete-comment() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --yes --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --comment)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--comment')
        return
        ;;
    esac
}

_gsp_issue_delete-body() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --yes --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --uri)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--uri')
        return
        ;;
    esac
}

_gsp_issue_adopt-baseline() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --source-digest)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--source-digest')
        return
        ;;
    esac
}

_gsp_issue_resume-mutation() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    esac
}

_gsp_pr() {
    repeating_flags=()
    non_repeating_flags=(--version -h --help)
    repeating_options=()
    non_repeating_options=()
    __gsp_offer_flags_options 0

    # Offer subcommand / subcommand argument completions
    local -r subcommand="${unparsed_words[0]}"
    unset 'unparsed_words[0]'
    unparsed_words=("${unparsed_words[@]}")
    case "${subcommand}" in
    create|list|view|edit|diff|comment|edit-comment|delete-comment|comments|review|reviews|threads|resolve|status|merge|close|reopen)
        # Offer subcommand argument completions
        "_gsp_pr_${subcommand}"
        ;;
    *)
        # Offer subcommand completions
        COMPREPLY+=($(compgen -W 'create list view edit diff comment edit-comment delete-comment comments review reviews threads resolve status merge close reopen' -- "${cur}"))
        ;;
    esac
}

_gsp_pr_create() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo -t --title -b --body -F --body-file --base --head --idempotency-key)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '-t'|'--title')
        return
        ;;
    '-b'|'--body')
        return
        ;;
    '-F'|'--body-file')
        return
        ;;
    '--base')
        return
        ;;
    '--head')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    esac
}

_gsp_pr_list() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --no-pager --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --state --author --search --sort --order --skip --max-count)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--state')
        return
        ;;
    '--author')
        return
        ;;
    '--search')
        return
        ;;
    '--sort')
        __gsp_add_completions -W 'number'$'\n''created'$'\n''updated'
        return
        ;;
    '--order')
        __gsp_add_completions -W 'asc'$'\n''desc'
        return
        ;;
    '--skip')
        return
        ;;
    '--max-count')
        return
        ;;
    esac
}

_gsp_pr_view() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --no-pager --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    esac
}

_gsp_pr_edit() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --title -b --body -F --body-file --idempotency-key)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--title')
        return
        ;;
    '-b'|'--body')
        return
        ;;
    '-F'|'--body-file')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    esac
}

_gsp_pr_diff() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --no-pager --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --round --color)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--round')
        return
        ;;
    '--color')
        return
        ;;
    esac
}

_gsp_pr_comment() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --blocking --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo -b --body -F --body-file --round --at --path --side --start-line --line --severity --category --reply-to --idempotency-key)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '-b'|'--body')
        return
        ;;
    '-F'|'--body-file')
        return
        ;;
    '--round')
        return
        ;;
    '--at')
        return
        ;;
    '--path')
        return
        ;;
    '--side')
        __gsp_add_completions -W 'base'$'\n''head'
        return
        ;;
    '--start-line')
        return
        ;;
    '--line')
        return
        ;;
    '--severity')
        __gsp_add_completions -W 'info'$'\n''low'$'\n''medium'$'\n''high'$'\n''critical'
        return
        ;;
    '--category')
        return
        ;;
    '--reply-to')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    esac
}

_gsp_pr_edit-comment() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --comment -b --body -F --body-file --idempotency-key)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--comment')
        return
        ;;
    '-b'|'--body')
        return
        ;;
    '-F'|'--body-file')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    esac
}

_gsp_pr_delete-comment() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --yes --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --comment)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--comment')
        return
        ;;
    esac
}

_gsp_pr_comments() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --no-pager --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --round --skip --max-count)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--round')
        return
        ;;
    '--skip')
        return
        ;;
    '--max-count')
        return
        ;;
    esac
}

_gsp_pr_review() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --comment --approve --request-changes --dry-run --version -h --help)
    repeating_options=(--unverified)
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --round -b --body -F --body-file --evidence-file --idempotency-key)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--round')
        return
        ;;
    '-b'|'--body')
        return
        ;;
    '-F'|'--body-file')
        return
        ;;
    '--evidence-file')
        return
        ;;
    '--unverified')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    esac
}

_gsp_pr_reviews() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --no-pager --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --round --skip --max-count)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--round')
        return
        ;;
    '--skip')
        return
        ;;
    '--max-count')
        return
        ;;
    esac
}

_gsp_pr_threads() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --state)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--state')
        __gsp_add_completions -W 'unresolved'$'\n''pending-recheck'$'\n''resolved'
        return
        ;;
    esac
}

_gsp_pr_resolve() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --thread --verdict --reason --at --idempotency-key)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--thread')
        return
        ;;
    '--verdict')
        __gsp_add_completions -W 'addressed'$'\n''no-longer-applies'$'\n''still-applies'
        return
        ;;
    '--reason')
        return
        ;;
    '--at')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    esac
}

_gsp_pr_status() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    esac
}

_gsp_pr_merge() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --match-head-commit --idempotency-key)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--match-head-commit')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    esac
}

_gsp_pr_close() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --comment-file --idempotency-key)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--comment-file')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    esac
}

_gsp_pr_reopen() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --comment-file --idempotency-key)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--comment-file')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    esac
}

_gsp_milestone() {
    repeating_flags=()
    non_repeating_flags=(--version -h --help)
    repeating_options=()
    non_repeating_options=()
    __gsp_offer_flags_options 0

    # Offer subcommand / subcommand argument completions
    local -r subcommand="${unparsed_words[0]}"
    unset 'unparsed_words[0]'
    unparsed_words=("${unparsed_words[@]}")
    case "${subcommand}" in
    list|view|create|edit|close|reopen|delete)
        # Offer subcommand argument completions
        "_gsp_milestone_${subcommand}"
        ;;
    *)
        # Offer subcommand completions
        COMPREPLY+=($(compgen -W 'list view create edit close reopen delete' -- "${cur}"))
        ;;
    esac
}

_gsp_milestone_list() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --no-pager --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --state --skip --max-count)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--state')
        __gsp_add_completions -W 'open'$'\n''closed'$'\n''all'
        return
        ;;
    '--skip')
        return
        ;;
    '--max-count')
        return
        ;;
    esac
}

_gsp_milestone_view() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    esac
}

_gsp_milestone_create() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --idempotency-key --description --due-on)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    '--description')
        return
        ;;
    '--due-on')
        return
        ;;
    esac
}

_gsp_milestone_edit() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --remove-due-on --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --idempotency-key --name --description --due-on)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    '--name')
        return
        ;;
    '--description')
        return
        ;;
    '--due-on')
        return
        ;;
    esac
}

_gsp_milestone_close() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --idempotency-key)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    esac
}

_gsp_milestone_reopen() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --idempotency-key)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    esac
}

_gsp_milestone_delete() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --yes --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --idempotency-key)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    esac
}

_gsp_ruleset() {
    repeating_flags=()
    non_repeating_flags=(--version -h --help)
    repeating_options=()
    non_repeating_options=()
    __gsp_offer_flags_options 0

    # Offer subcommand / subcommand argument completions
    local -r subcommand="${unparsed_words[0]}"
    unset 'unparsed_words[0]'
    unparsed_words=("${unparsed_words[@]}")
    case "${subcommand}" in
    list|view|check|set|delete)
        # Offer subcommand argument completions
        "_gsp_ruleset_${subcommand}"
        ;;
    *)
        # Offer subcommand completions
        COMPREPLY+=($(compgen -W 'list view check set delete' -- "${cur}"))
        ;;
    esac
}

_gsp_ruleset_list() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    esac
}

_gsp_ruleset_view() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    esac
}

_gsp_ruleset_check() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    esac
}

_gsp_ruleset_set() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --allow-create --no-allow-create --allow-update --no-allow-update --allow-delete --no-allow-delete --require-fast-forward --no-require-fast-forward --require-pull-request --no-require-pull-request --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --idempotency-key --min-role --required-approvals --priority)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    '--min-role')
        return
        ;;
    '--required-approvals')
        return
        ;;
    '--priority')
        return
        ;;
    esac
}

_gsp_ruleset_delete() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --yes --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --idempotency-key)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--idempotency-key')
        return
        ;;
    esac
}

_gsp_mention() {
    repeating_flags=()
    non_repeating_flags=(--version -h --help)
    repeating_options=()
    non_repeating_options=()
    __gsp_offer_flags_options 0

    # Offer subcommand / subcommand argument completions
    local -r subcommand="${unparsed_words[0]}"
    unset 'unparsed_words[0]'
    unparsed_words=("${unparsed_words[@]}")
    case "${subcommand}" in
    candidates)
        # Offer subcommand argument completions
        "_gsp_mention_${subcommand}"
        ;;
    *)
        # Offer subcommand completions
        COMPREPLY+=($(compgen -W 'candidates' -- "${cur}"))
        ;;
    esac
}

_gsp_mention_candidates() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --no-pager --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --issue --pull-request --prefix --skip --max-count)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--issue')
        return
        ;;
    '--pull-request')
        return
        ;;
    '--prefix')
        return
        ;;
    '--skip')
        return
        ;;
    '--max-count')
        return
        ;;
    esac
}

_gsp_lsp() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    esac
}

_gsp_events() {
    repeating_flags=()
    non_repeating_flags=(--version -h --help)
    repeating_options=()
    non_repeating_options=()
    __gsp_offer_flags_options 0

    # Offer subcommand / subcommand argument completions
    local -r subcommand="${unparsed_words[0]}"
    unset 'unparsed_words[0]'
    unparsed_words=("${unparsed_words[@]}")
    case "${subcommand}" in
    list|watch)
        # Offer subcommand argument completions
        "_gsp_events_${subcommand}"
        ;;
    *)
        # Offer subcommand completions
        COMPREPLY+=($(compgen -W 'list watch' -- "${cur}"))
        ;;
    esac
}

_gsp_events_list() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --no-pager --version -h --help)
    repeating_options=(--kind)
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --after --max-count)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--after')
        return
        ;;
    '--kind')
        return
        ;;
    '--max-count')
        return
        ;;
    esac
}

_gsp_events_watch() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    repeating_options=(--kind)
    non_repeating_options=(--profile --timeout-seconds --session-store -R --repo --after --interval --pull-request --issue --actor --round --count --wait-seconds)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '-R'|'--repo')
        return
        ;;
    '--after')
        return
        ;;
    '--kind')
        return
        ;;
    '--interval')
        return
        ;;
    '--pull-request')
        return
        ;;
    '--issue')
        return
        ;;
    '--actor')
        return
        ;;
    '--round')
        return
        ;;
    '--count')
        return
        ;;
    '--wait-seconds')
        return
        ;;
    esac
}

_gsp_notifications() {
    repeating_flags=()
    non_repeating_flags=(--version -h --help)
    repeating_options=()
    non_repeating_options=()
    __gsp_offer_flags_options 0

    # Offer subcommand / subcommand argument completions
    local -r subcommand="${unparsed_words[0]}"
    unset 'unparsed_words[0]'
    unparsed_words=("${unparsed_words[@]}")
    case "${subcommand}" in
    list|show|read)
        # Offer subcommand argument completions
        "_gsp_notifications_${subcommand}"
        ;;
    *)
        # Offer subcommand completions
        COMPREPLY+=($(compgen -W 'list show read' -- "${cur}"))
        ;;
    esac
}

_gsp_notifications_list() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --all --no-pager --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --skip --max-count)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--skip')
        return
        ;;
    '--max-count')
        return
        ;;
    esac
}

_gsp_notifications_show() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    esac
}

_gsp_notifications_read() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --all --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store)
    __gsp_offer_flags_options -1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    esac
}

_gsp_notify() {
    repeating_flags=()
    non_repeating_flags=(--version -h --help)
    repeating_options=()
    non_repeating_options=()
    __gsp_offer_flags_options 0

    # Offer subcommand / subcommand argument completions
    local -r subcommand="${unparsed_words[0]}"
    unset 'unparsed_words[0]'
    unparsed_words=("${unparsed_words[@]}")
    case "${subcommand}" in
    status|webhook|email|test)
        # Offer subcommand argument completions
        "_gsp_notify_${subcommand}"
        ;;
    *)
        # Offer subcommand completions
        COMPREPLY+=($(compgen -W 'status webhook email test' -- "${cur}"))
        ;;
    esac
}

_gsp_notify_status() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    esac
}

_gsp_notify_webhook() {
    repeating_flags=()
    non_repeating_flags=(--version -h --help)
    repeating_options=()
    non_repeating_options=()
    __gsp_offer_flags_options 0

    # Offer subcommand / subcommand argument completions
    local -r subcommand="${unparsed_words[0]}"
    unset 'unparsed_words[0]'
    unparsed_words=("${unparsed_words[@]}")
    case "${subcommand}" in
    set|remove)
        # Offer subcommand argument completions
        "_gsp_notify_webhook_${subcommand}"
        ;;
    *)
        # Offer subcommand completions
        COMPREPLY+=($(compgen -W 'set remove' -- "${cur}"))
        ;;
    esac
}

_gsp_notify_webhook_set() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --disable --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store --url-file --format)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    '--url-file')
        return
        ;;
    '--format')
        __gsp_add_completions -W 'text'$'\n''json'
        return
        ;;
    esac
}

_gsp_notify_webhook_remove() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    esac
}

_gsp_notify_email() {
    repeating_flags=()
    non_repeating_flags=(--version -h --help)
    repeating_options=()
    non_repeating_options=()
    __gsp_offer_flags_options 0

    # Offer subcommand / subcommand argument completions
    local -r subcommand="${unparsed_words[0]}"
    unset 'unparsed_words[0]'
    unparsed_words=("${unparsed_words[@]}")
    case "${subcommand}" in
    set|verify|remove|prompt)
        # Offer subcommand argument completions
        "_gsp_notify_email_${subcommand}"
        ;;
    *)
        # Offer subcommand completions
        COMPREPLY+=($(compgen -W 'set verify remove prompt' -- "${cur}"))
        ;;
    esac
}

_gsp_notify_email_set() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    esac
}

_gsp_notify_email_verify() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    esac
}

_gsp_notify_email_remove() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --dry-run --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    esac
}

_gsp_notify_email_prompt() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store)
    __gsp_offer_flags_options 1

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    esac

    # Offer positional completions
    case "${positional_number}" in
    1)
        __gsp_add_completions -W 'ask'$'\n''never'
        return
        ;;
    esac
}

_gsp_notify_test() {
    repeating_flags=()
    non_repeating_flags=(--json --verbose --non-interactive --version -h --help)
    repeating_options=()
    non_repeating_options=(--profile --timeout-seconds --session-store)
    __gsp_offer_flags_options 0

    # Offer option value completions
    case "${prev}" in
    '--profile')
        return
        ;;
    '--timeout-seconds')
        return
        ;;
    '--session-store')
        __gsp_add_completions -W 'keychain'$'\n''file'
        return
        ;;
    esac
}

_gsp_completion() {
    repeating_flags=()
    non_repeating_flags=(--version -h --help)
    repeating_options=()
    non_repeating_options=()
    __gsp_offer_flags_options 1

    # Offer positional completions
    case "${positional_number}" in
    1)
        __gsp_add_completions -W 'bash'$'\n''zsh'$'\n''fish'
        return
        ;;
    esac
}

_gsp_help() {
    repeating_flags=()
    non_repeating_flags=(--version)
    repeating_options=()
    non_repeating_options=()
    __gsp_offer_flags_options -1
}

complete -o filenames -F _gsp gsp