#!/bin/bash

LEC_REPO_ROOT="${LIFERAY_ENVIRONMENT_COMPOSER_HOME:?The LIFERAY_ENVIRONMENT_COMPOSER_HOME environment variable must be set}"

LEC_WORKSPACES_DIR="${LIFERAY_ENVIRONMENT_COMPOSER_WORKSPACES_DIR}"
if [[ -z "${LEC_WORKSPACES_DIR}" ]]; then
	LEC_WORKSPACES_DIR="${LEC_REPO_ROOT}/../lec-workspaces"
fi

if [ ! -d "${LXC_REPOSITORY_PATH}" ] && [ -d "${HOME}/dev/projects/liferay-lxc" ]; then
	LXC_REPOSITORY_PATH="${HOME}/dev/projects/liferay-lxc"
fi

PROJECT_DIRECTORY=""

_column() {
	if [[ "$(uname)" == "Darwin" ]]; then
		if ! command -v "$(brew --prefix util-linux)/bin/column" &>/dev/null; then
			brew install util-linux
		fi

		"$(brew --prefix util-linux)/bin/column" "${@}"

		return
	fi

	column "${@}"
}

#
# Helper function for fzf
#

# shellcheck disable=SC2034
export FZF_DEFAULT_OPTS="--ansi --color='dark' --header='Type to filter results' --height='50'% --info='inline' --reverse"

_fzf() {
	if [[ -x "${LEC_REPO_ROOT}/scripts/cli/dependencies/fzf" ]]; then
		"${LEC_REPO_ROOT}/scripts/cli/dependencies/fzf" "${@}"

		return
	fi

	if ! _check_dependency fzf; then
		_print_warn "Dependency \"fzf\" is not installed. Please install it following the instructions here: https://junegunn.github.io/fzf/installation/"
	fi

	fzf "${@}"
}

#
# Git helper functions
#

_git() {
	git -C "${LEC_REPO_ROOT}" "${@}"
}

#
# Color and printing functions
#

C_BLUE=""
C_BOLD=""
C_GREEN=""
C_NC=""
C_RED=""
C_RESET=""
C_YELLOW=""

if [[ -z "${LEC_COLORS_DISABLED}" ]] && tput setaf 1 >/dev/null 2>&1; then
	C_BLUE="$(tput setaf 6)"
	C_BOLD="$(tput bold)"
	C_GREEN="$(tput setaf 2)"
	C_NC="$(tput op)"
	C_RED="$(tput setaf 1)"
	C_RESET="$(tput sgr0)"
	C_YELLOW="$(tput setaf 3)"
fi

_print() {
	local color="${1}"
	shift

	printf "${C_BOLD}${color}>>>${C_NC} %s${C_RESET}\n" "${*}"
}

_print_error() {
	_print "${C_RED}" "${*}"
}

_print_step() {
	_print "${C_BLUE}" "${*}"
}

_print_success() {
	_print "${C_GREEN}" "${*}"
}

_print_warn() {
	_print "${C_YELLOW}" "${*}"
}

#
# Control flow functions
#

_cancel() {
	echo "Canceled"
	exit 0
}
_cancelIfEmpty() {
	if [[ -z "${1}" ]]; then
		_cancel
	fi
}
_errorExit() {
	_print_error "${*}"
	exit 1
}
_printHelpAndExit() {
	cat <<-EOF
		${C_BOLD}Liferay Environment Composer CLI${C_RESET}

		${C_BOLD}USAGE:${C_RESET}
		  lec <command>

		${C_BOLD}COMMANDS:${C_RESET}
		  init [<ticket>] [<version>] [--start]     Create a new Composer project. The "--start" flag starts the Composer project after it is created.
		  service                                   Select enabled services
		  start                                     Start a Composer project
		  stop                                      Stop a Composer project
		  clean                                     Stop a Composer project and remove Docker volumes
		  exportData                                Export container data for a Composer project
		  hotfix                                    Download a hotfix
		  hotfix --smoke-test [<version>] <hotfix>  Start a lightweight liferay/dxp container with a hotfix and check its startup, the log,
		                                            ds:unsatisfied and upgrade:check. <hotfix> is a URL, a local zip, or a quarterly hotfix name such as
		                                            liferay-dxp-2026.q2.6-hotfix-24.zip, which also gives the version. Without <hotfix>, select one for the
		                                            current project's version.
		  hotfix --smoke-test stop [<container>]    Remove all hotfix smoke test containers, or only the given one
		  list [<entity>]                           List entities of a various types
		  ports                                     List exposed ports for a Composer project
		  remove, rm [<project identifier>]         Completely tear down and remove one or more Composer projects
		  restart [--clean]                         Restarts a running Composer project. The "--clean" flag removes Docker volumes and images during the shutdown.
		  share [--export] [--encrypt|--no-encrypt] Save a Composer workspace for sharing. Prompts to encrypt the archive with AES-256.
		                                            The "--export" flag exports the container data before saving the workspace.
		                                            The "--encrypt" flag skips the prompt and encrypts the archive.
		                                            The "--no-encrypt" flag skips the prompt and leaves the archive unencrypted.
		                                            The LEC_SHARE_ENCRYPT_MODE environment variable sets the default when neither flag is passed.
		                                            Set it to "1", "true", or "yes" to encrypt, or "0", "false", or "no" to skip encryption.
		  update [--unstable]                       Check for updates to Composer and lec. The "--unstable" flag updates to latest master branch.
		  version                                   Prints the current version of lec

		  importDLStructure <sourceDir>             Import a Document Library (file structure only, no content) into configs/common/data/document_library

		${C_BOLD}FLAGS:${C_RESET}
		  -p, --project PROJECT_IDENTIFIER          Pass in a project directory or name to commands that operate on a project. If not provided, the current working
		                                            is used. Supported commands are: clean, exportData, hotfix, importDLStructure, remove, share, start, and stop.

		${C_BOLD}SHELL FUNCTIONS:${C_RESET}
		  lecd [project name]                       Jump to a project
		  lec-init                                  Same as "init", but also jumps to the project after it is created

	EOF

	exit 0
}

#
# Interactivity functions
#
_confirm() {
	local message="${*}"

	printf "${C_BOLD}%s (y/N): ${C_RESET}" "${message}"
	read -r -n1

	echo

	if [ "${REPLY}" != "y" ] && [ "${REPLY}" != "Y" ]; then
		return 1
	fi
}
_prompt() {
	printf "${C_BOLD}%s${C_RESET}" "${1:?Provide prompt text}"
	read -r "${2:?Need a variable to write response to}"
}
_promptSecret() {
	printf "${C_BOLD}%s${C_RESET}" "${1:?Provide prompt text}"

	if ! read -r -s "${2:?Need a variable to write response to}"; then
		echo

		return 1
	fi

	echo
}
_select() {
	local prompt_message="${1}"
	shift

	_fzf -i --prompt "${prompt_message} > " "${@}"
}

_selectMultiple() {
	local prompt_message="${1}"
	shift

	_fzf -i --multi --marker="*" --prompt "${prompt_message} > " "${@}"
}

#
# Dependencies
#

_is_program() {
	local program="${1}"

	command -v "${program}" >/dev/null
}

_check_dependency() {
	local dependency="${1}"

	if _is_program "${dependency}"; then
		return
	fi

	if ! _confirm "Do you want to try to install dependency ${dependency}?"; then
		return 1
	fi

	# Mac or Linux if brew is present
	if _is_program brew; then
		brew install "${dependency}"

	# Ubuntu
	elif _is_program apt; then
		sudo apt install "${dependency}"

	elif _is_program apt-get; then
		sudo apt-get install "${dependency}"

	# Fedora
	elif _is_program dnf; then
		sudo dnf install "${dependency}"

	# Arch
	elif _is_program pacman; then
		sudo pacman -S "${dependency}"

	else
		return 1

	fi
}

_check_dependencies() {
	if ! _check_dependency jq; then
		_print_warn "Dependency \"jq\" is not installed. Please install it following the instructions here: https://jqlang.org/download/"
	fi
}

#
# The root project dir of where the current working directory, if any
#

_getRunningProjectDir() {
	local project_locator="${1%/}"

	_listRunningProjects | grep -e "/${project_locator}$" -e "${project_locator}"
}
_getProjectRoot() {
	local dir="${1}"

	if [[ -z "${dir}" ]]; then
		return 1
	fi

	if [[ -f "${dir}" ]]; then
		dir="${dir%/*}"
	fi

	while [[ -d "${dir}" ]]; do
		if [[ -d "${dir}/compose-recipes" ]]; then
			(
				cd "${dir}" 2>/dev/null || return 1

				echo "${PWD}"
			)

			return
		fi

		dir="${dir}/.."
	done

	return 1
}

_getProjectDir() {
	local projectDir
	local projectLocator="${1}"

	if [[ -z "${projectLocator}" ]]; then
		return 1
	fi

	projectDir="$(_getProjectRoot "${projectLocator}")"
	if [[ -d "${projectDir}" ]]; then
		echo "${projectDir}"
		return
	fi

	projectDir="$(_getWorktreeDir "${projectLocator}")"
	if [[ -d "${projectDir}" ]]; then
		echo "${projectDir}"
		return
	fi

	projectDir="$(_getRunningProjectDir "${projectLocator}")"
	if [[ -d "${projectDir}" ]]; then
		echo "${projectDir}"
		return
	fi

	return 1
}

#
# Download releases.json file if it is missing or out of date
#

LIFERAY_WORKSPACE_HOME="$HOME/.liferay/workspace"

RELEASES_JSON_FILE="${LIFERAY_WORKSPACE_HOME}/releases.json"

RELEASES_JSON_URLS=(
	"https://releases-cdn.liferay.com/releases.json"
	"https://releases.liferay.com/releases.json"
)

_verifyReleasesJsonFile() {
	jq . "${RELEASES_JSON_FILE}" &>/dev/null
}
_checkReleasesJsonFile() {
	if ! _verifyReleasesJsonFile; then
		rm "${RELEASES_JSON_FILE}" &>/dev/null
	fi

	local backupJson

	if [[ -f "${RELEASES_JSON_FILE}" ]]; then
		backupJson="$(cat "${RELEASES_JSON_FILE}")"
	fi

	for url in "${RELEASES_JSON_URLS[@]}"; do
		_checkReleasesJsonFileURL "${url}"

		if _verifyReleasesJsonFile; then
			return
		fi

		rm "${RELEASES_JSON_FILE}" &>/dev/null
	done

	if [[ "${backupJson}" ]]; then
		echo "${backupJson}" >"${RELEASES_JSON_FILE}"
	fi

	return 1
}
_checkReleasesJsonFileURL() {
	local releases_json_url="${1}"

	local curl_cmd
	local etag_status_code
	local releases_json_etag_file="${LIFERAY_WORKSPACE_HOME}/releases-json.etag"

	if [[ ! -d "${LIFERAY_WORKSPACE_HOME}" ]]; then
		mkdir -p "${LIFERAY_WORKSPACE_HOME}"
	fi

	curl_cmd=(curl --silent --output "${RELEASES_JSON_FILE}" --etag-save "${releases_json_etag_file}" "${releases_json_url}")

	if [[ ! -f "${RELEASES_JSON_FILE}" ]]; then
		"${curl_cmd[@]}"
		return
	fi

	etag_status_code="$(curl --silent --etag-compare "${releases_json_etag_file}" -w "%{http_code}" "${releases_json_url}")"

	if [[ "${etag_status_code}" != 304 ]]; then
		"${curl_cmd[@]}"
		return
	fi
}

_showReleasesJsonFile() {
	_checkReleasesJsonFile

	jq '.' "${RELEASES_JSON_FILE}"
}

#
# Helper functions to list information
#

_listFunctions() {
	local prefix="${1}"

	compgen -A function "${prefix}"
}

_listPrefixedFunctions() {
	local prefix="${1:?Prefix required}"

	_listFunctions "${prefix}" | sed "s/^${prefix}//g"
}

_listPrivateCommands() {
	_listPrefixedFunctions "_cmd_"
}
_listPublicCommands() {
	_listPrefixedFunctions "cmd_"
}
_listReleases() {
	_checkReleasesJsonFile

	jq '.[].releaseKey' -r "${RELEASES_JSON_FILE}"
}
_listRunningProjects() {
	docker compose ls --format=json | jq -r '.[] | .ConfigFiles' | sed 's@,@\n@g' | grep compose-recipes | sed 's,/compose-recipes/.*,,g' | sort -u
}
_listSaaSEnvironments() {
	if [ ! -d "${LXC_REPOSITORY_PATH}/automation/environment-descriptors" ]; then
		return 0
	fi

	find "${LXC_REPOSITORY_PATH}/automation/environment-descriptors" -name '*.json' | sed -E 's,^.*/([^/]*).json$,\1,g'
}
_listWorktrees() {
	_git worktree prune

	_git worktree list --porcelain | grep worktree | awk '{print $2}'
}

#
# Command helper functions
#

_getClosestCommand() {
	local command="${1}"

	_listPublicCommands | _fzf --filter "${command}" | head -n 1
}
_verifyCommand() {
	local command="${1}"

	_listPublicCommands | grep -q "^${command}$"
}
_verifyListableEntity() {
	local entity="${1}"

	_listPrefixedFunctions _list_ | grep -wq "${entity}"
}

#
# General helper functions
#

_clean() {
	local project_directory="${1}"

	(
		cd "${project_directory}" || exit

		_print_step "Removing manually deleted worktrees"
		_git worktree prune

		_print_step "Stopping environment and deleting volumes"
		./gradlew stop -Plr.docker.environment.clear.volume.data=true

		_print_step "Cleaning the Gradle build"
		./gradlew clean

		local project_name
		project_name="$(_getComposeProjectName "${project_directory}")"

		if _projectHasDockerImages "${project_name}"; then
			_print_step "Removing Docker images..."
			_listDockerImages "${project_name}" | xargs -I{} docker image rm -f {}
		fi

		_print_success "Done"
	)
}

_checkHotfix() {
	local container="${1}"
	local hotfix_id="${2}"
	local log_file="${3}"

	local ds_status
	local error_count
	local installed_patches
	local upgrade_status
	local verdict="OK"

	_print_step "Waiting 30 seconds for late bundles to settle"
	sleep 30

	docker logs "${container}" >"${log_file}" 2>&1

	_print_step "Patch lines from the log"
	grep -iE "patch|hotfix" "${log_file}" | grep -vE "^\s+at " | head -n 20

	local errors
	errors="$(grep -E "^[0-9-]+ [0-9:.]+ ERROR" "${log_file}" | grep -iv "license is expired" | cut -c 25- | sort | uniq -c | sort -rn | head -n 40)"

	_print_step "ERROR lines (count, message)"
	echo "${errors:-(none)}"

	local exceptions
	exceptions="$(grep -nE "(Exception|Error)(:|$)" "${log_file}" | grep -vE "^[0-9]+:\s+at " | head -n 20)"

	_print_step "Exceptions (first lines)"
	echo "${exceptions:-(none)}"

	_print_step "ds:unsatisfied"
	_runGogoCommand "${container}" "ds:unsatisfied"
	ds_status=$?

	_print_step "upgrade:check"
	_runGogoCommand "${container}" "upgrade:check"
	upgrade_status=$?

	installed_patches="$(grep -o "The following patches are installed: .*" "${log_file}" | tail -n 1 | sed "s/.*installed: //")"

	if [[ -z "${installed_patches}" ]]; then
		installed_patches="$(grep -oE "hotfix-[0-9]+(-[0-9]+)? is installed on the system" "${log_file}" | sed "s/ is installed.*//" | paste -sd, -)"
	fi
	error_count="$(grep -E "^[0-9-]+ [0-9:.]+ ERROR" "${log_file}" | grep -civ "license is expired")"

	echo
	_print_step "Result"

	if grep -qE "(^|[ ,])${hotfix_id}([ ,]|$)" <<<"${installed_patches}"; then
		echo "  [OK] Hotfix installed: ${installed_patches}"
	else
		echo "  [KO] ${hotfix_id} is not in the installed patches (${installed_patches:-none})"
		verdict="KO"
	fi

	echo "  [OK] Portal started"

	case "${ds_status}" in
	0) echo "  [OK] ds:unsatisfied is empty" ;;
	1) echo "  [KO] ds:unsatisfied lists unsatisfied components" && verdict="KO" ;;
	*) echo "  [KO] ds:unsatisfied could not run" && verdict="KO" ;;
	esac

	case "${upgrade_status}" in
	0) echo "  [OK] upgrade:check is empty" ;;
	1) echo "  [KO] upgrade:check lists pending upgrades" && verdict="KO" ;;
	*) echo "  [KO] upgrade:check could not run" && verdict="KO" ;;
	esac

	if [[ "${error_count}" -gt 0 ]]; then
		echo "  [??] ${error_count} unexpected ERROR line(s) in the log, review them above"
	else
		echo "  [OK] No unexpected ERROR lines in the log"
	fi

	echo

	if [[ "${verdict}" != "OK" ]]; then
		_print_error "VERDICT: KO"
		return 1
	fi

	_print_success "VERDICT: OK"
}
_getComposeProjectName() {
	local projectDir="${1}"

	echo "${projectDir##*/}" | tr "[:upper:]" "[:lower:]"
}
_getServicePorts() {
	local projectDir="${1}"
	local serviceName="${2}"
	# shellcheck disable=SC2016
	local template

	read -r -d '' template <<-'EOF'
		NAME,CONTAINER PORT,HOST PORT,WEB LINK,NAMESPACED LINK
		{{range .Publishers -}}
			{{if eq .URL "0.0.0.0"}}
				{{- $.Name}},
				{{- .TargetPort}},
				{{- .PublishedPort}},
				{{- if eq .PublishedPort 443}}https{{else}}http{{end}}://localhost:{{.PublishedPort}},
				{{- "-"}}
			{{end}}
		{{- end}}
	EOF

	local hostname
	hostname="$(_getComposeProjectName "${projectDir}").localhost"

	(
		cd "${projectDir}" || exit 1

		docker compose ps ${serviceName:+"${serviceName}"} --format "${template}" |
			sed -E "s@((https?://)localhost:(80|443|8080|8443|9080)),-@\1,\2${hostname}:\3@g" |
			_column --keep-empty-lines --separator ',' --table |
			tee /dev/tty |
			grep -q "${hostname}" &&
			printf "Tip: Use the 'NAMESPACED LINK' when running multiple projects at once to keep browser sessions isolated.\n"
	)
}
_getWorktreeDir() {
	local worktree_name="${1}"

	_listWorktrees | grep "/${worktree_name}$"
}
_list_projects() {
	_listWorktrees
}
_list_releases() {
	_listReleases
}
_list_runningProjects() {
	_listRunningProjects
}
_list_saasEnvironments() {
	_listSaaSEnvironments
}
_removeWorktree() {
	local worktree="${1:?Worktree directory required}"

	local worktree_name="${worktree##*/}"

	_print_step "Removing project dir..."
	_git worktree remove --force "${worktree_name}"

	_print_step "Removing Git branch..."
	_git branch -D "${worktree_name}"

	_print_success "Project ${worktree_name} removed"
}
_resolveReleaseKey() {
	local version="${1#dxp-}"

	local candidate

	for candidate in "dxp-${version}" "dxp-${version}-lts" "dxp-${version%-lts}"; do
		if _isReleaseVersion "${candidate}"; then
			echo "${candidate}"
			return
		fi
	done

	return 1
}
_runGogoCommand() {
	local container="${1}"
	local command="${2}"

	local output
	local result

	# shellcheck disable=SC2016
	output="$(docker exec "${container}" bash -c '
		if command -v telnet >/dev/null; then
			(sleep 2; echo "${0}"; sleep 20; echo "disconnect"; sleep 1; echo "y"; sleep 1) | telnet localhost 11311 2>&1
		else
			exec 3<>/dev/tcp/localhost/11311
			(sleep 2; echo "${0}"; sleep 20; echo "disconnect"; sleep 1; echo "y") >&3 &
			timeout 26 cat <&3
		fi
	' "${command}" | tr -d '\r')"

	if ! grep -q "g!" <<<"${output}"; then
		echo "(could not reach Gogo Shell)"
		return 2
	fi

	result="$(sed -n "\\|${command}|,/disconnect/p" <<<"${output}" | grep -vE "^(g! )?(${command}|disconnect)?\s*$")"

	if [[ -n "${result}" ]]; then
		echo "${result}"
		return 1
	fi

	echo "(empty)"
}
_selectHotfixURL() {
	local dxpVersion="${1#dxp-}"

	if [[ ${dxpVersion} == 7.0* ]]; then
		dxpVersion=7.0.10
	elif [[ ${dxpVersion} == 7.1* ]]; then
		dxpVersion=7.1.10
	elif [[ ${dxpVersion} == 7.2* ]]; then
		dxpVersion=7.2.10
	elif [ "${dxpVersion}" == "7.3-u36" ]; then
		dxpVersion=7.3.10-u36
	elif [[ ${dxpVersion} == 7.3* ]]; then
		dxpVersion=7.3.10
	elif [[ ${dxpVersion} == 7.4* ]]; then
		dxpVersion=7.4.13
	fi

	local hotfixFileName
	hotfixFileName=$(curl -s "https://hotfixes.liferay.com/${dxpVersion}/" | grep -o '<a href="[^"]*">' | cut -d'"' -f 2 | grep 'hotfix-' | _select "Select a hotfix number" --exact --query="hotfix-")

	if [[ -z "${hotfixFileName}" ]]; then
		return
	fi

	echo "https://hotfixes.liferay.com/${dxpVersion}/${hotfixFileName}"
}
_selectLiferayRelease() {
	local promptMessage="Select a Liferay release"

	if [ -d "${LXC_REPOSITORY_PATH}" ]; then
		promptMessage="${promptMessage} or LXC ID"
	fi

	local delimiter=" :: "

	(
		echo "${C_YELLOW}Nightly${C_NC}${delimiter}master"
		_listReleases | sed "s,^,${C_GREEN}Release${C_NC}${delimiter},g"
		_listSaaSEnvironments | sed "s,^,${C_BLUE}LXC${C_NC}    ${delimiter},g"
	) | _select "${promptMessage}" | awk -F "${delimiter}" '{print $2}'
}
_selectServices() {
	local projectDir="${1}"

	(
		cd "${projectDir}" || exit

		local all_options
		all_options=$(grep '^lr.docker.environment.service.enabled' gradle.properties | awk -F'[][]' '{ print $2 }' | sort -u)

		local old_selected
		old_selected=$(grep '^lr.docker.environment.service.enabled' gradle*.properties | grep -F '=true' | awk -F'[][]' '{ print $2 }')

		local fzf_bind
		fzf_bind='tab:toggle+clear-query'

		if [ "" != "${old_selected}" ]; then
			fzf_bind="${fzf_bind},start:select-all+clear-query"
		fi

		local fzf_query
		fzf_query="liferay"

		if [ "" != "${old_selected}" ]; then
			fzf_query="$(echo "${old_selected}" | tr '\n' '|' | sed 's/|/ | /g')"
		fi

		local new_selected
		new_selected=$(echo "${all_options}" | _selectMultiple "Choose services to enable (Tab to select multiple)" --bind "${fzf_bind}" --query="${fzf_query}" --sync)

		if [ "" != "${new_selected}" ]; then
			for item in ${all_options}; do
				local is_old
				is_old="$(echo "${old_selected}" | grep -c "^${item}$")"

				local is_new
				is_new="$(echo "${new_selected}" | grep -c "^${item}$")"

				if [[ ${is_old} -eq 0 ]] && [[ ${is_new} -ne 0 ]]; then
					_writeProperty "lr.docker.environment.service.enabled\[${item}\]" "true" gradle.properties
					test -f gradle-local.properties && sed -i.bak "/lr.docker.environment.service.enabled\[${item}\]/d" gradle-local.properties && rm gradle-local.properties.bak
				elif [[ ${is_old} -ne 0 ]] && [[ ${is_new} -eq 0 ]]; then
					_writeProperty "lr.docker.environment.service.enabled\[${item}\]" "false" gradle.properties
					test -f gradle-local.properties && sed -i.bak "/lr.docker.environment.service.enabled\[${item}\]/d" gradle-local.properties && rm gradle-local.properties.bak
				fi
			done
		fi

		_print_success "The following services are enabled:"
		grep --colour=never '^lr.docker.environment.service.enabled.*=true' gradle*.properties
	)
}
_startProject() {
	local projectDir="${1}"

	(
		cd "${projectDir}" || exit

		if ! ./gradlew start; then
			exit 1
		fi
	)
}
_tailProjectLogs() {
	local projectDir="${1}"

	(
		cd "${projectDir}" || exit

		docker compose logs -f
	)
}
_isLXCVersion() {
	local lxc_version="${1}"

	_listSaaSEnvironments | grep -q "^${lxc_version}$"
}
_isMasterVersion() {
	local liferay_version="${1}"

	if [[ "${liferay_version}" == "master" ]]; then
		return 0
	fi

	return 1
}
_isReleaseVersion() {
	local liferay_version="${1}"

	_listReleases | grep -q "^${liferay_version}$"
}

_listDockerImages() {
	local project_name="${1}"

	if [[ -z "${project_name}" ]]; then
		return
	fi

	docker image ls --format "{{.Repository}}" | grep -i -F "${project_name}" | grep -i "^${project_name}-"
}
_projectHasDockerImages() {
	local projectName="${1}"

	_listDockerImages "${projectName}" &>/dev/null
}
_verifyLiferayVersion() {
	local liferay_version="${1}"

	if _isLXCVersion "${liferay_version}"; then
		return 0
	fi

	if _isMasterVersion "${liferay_version}"; then
		return 0
	fi

	if _isReleaseVersion "${liferay_version}"; then
		return 0
	fi

	_errorExit "'${liferay_version}' is not a valid Liferay version"
}
_writeLiferayVersion() {
	local worktree_dir="${1}"
	local liferay_version="${2}"

	(
		cd "${worktree_dir}" || exit

		if _isLXCVersion "${liferay_version}"; then
			_writeProperty "lr.docker.environment.lxc.environment.name" "${liferay_version}" gradle.properties

			echo "LXC environment set to ${liferay_version} in gradle.properties"
			./gradlew copyLiferayLXCRepositoryConfigurations

			return
		fi

		if _isMasterVersion "${liferay_version}"; then
			local latest_docker_tag

			latest_docker_tag="$(curl -s "https://registry.hub.docker.com/v2/repositories/liferay/dxp/tags/?page_size=100" | jq -r '.results.[].name | select(endswith("nightly"))' | head -n 1)"

			if [[ -z "${latest_docker_tag}" ]]; then
				latest_docker_tag="7.4.13.nightly"
			fi

			local docker_image="liferay/dxp:${latest_docker_tag}"

			_writeProperty "liferay.workspace.docker.image.liferay" "${docker_image}" gradle.properties

			echo "Docker image set to ${docker_image} in gradle.properties"

			return
		fi

		if _isReleaseVersion "${liferay_version}"; then
			_writeProperty "liferay.workspace.product" "${liferay_version}" gradle.properties

			echo "Liferay version set to ${liferay_version} in gradle.properties"

			return
		fi
	)
}
_writeProperty() {
	local key="${1:?Need a key}"
	local value="${2:?Need a value}"
	local file="${3}"

	if [[ ! -f "${file}" ]]; then
		_errorExit "${file} is not a valid file"
	fi

	sed -E -i.bak "s,^#?${key}=.*$,${key}=${value//,/\,},g" "${file}"
	rm "${file}.bak"
}

#
# PRIVATE COMMAND DEFINITIONS
#

_cmd_bats() {
	git submodule update --init --recursive

	export BATS_FILE_EXTENSION="test.sh"

	"${LEC_REPO_ROOT}/scripts/vendor/bats/bin/bats" "${@}"
}
_cmd_commands() {
	printf "\n${C_BOLD}%s${C_RESET}\n\n" "Public Commands:"
	_listPublicCommands | sed 's,^,  ,g'

	printf "\n${C_BOLD}%s${C_RESET}\n\n" "Private Commands:"
	_listPrivateCommands | sed 's,^,  ,g'
}
_cmd_completions() {
	local type="${1}"

	case "${type}" in
	commands)
		_listPublicCommands
		;;
	entities)
		_listPrefixedFunctions _list_
		;;
	flags)
		local command="${2}"

		case "${command}" in
		hotfix)
			echo "--smoke-test"
			;;
		init)
			echo "--service"
			echo "--start"
			;;
		restart)
			echo "--clean"
			;;
		share)
			echo "--encrypt"
			echo "--export"
			echo "--no-encrypt"
			;;
		update)
			echo "--unstable"
			;;
		esac
		;;
	projects)
		_list_projects
		;;
	esac
}
_cmd_fn() {
	"${1}" "${@:2}"
}
_cmd_gw() {
	_checkProjectDirectory "${PWD}"

	(
		cd "${PROJECT_DIRECTORY}" || exit

		./gradlew "${@}"
	)
}
_cmd_setupLocalFzf() {
	local pattern

	if [[ -f scripts/cli/dependencies/fzf ]]; then
		rm scripts/cli/dependencies/fzf
	fi

	pattern="$(gh -R junegunn/fzf release view 0.29.0 --json assets --jq ".assets.[].name" | grep -v checksum | _fzf)"

	if [[ -z "${pattern}" ]]; then
		return 1
	fi

	gh -R junegunn/fzf release download 0.29.0 --pattern="*${pattern}" --clobber

	case "${pattern}" in
	*.zip)
		echo "Extracting ZIP archive: ${pattern}"
		unzip -o "${pattern}" -d scripts/cli/dependencies || exit 1
		;;
	*.tar.gz | *.tgz)
		echo "Extracting TGZ archive: ${pattern}"
		tar -xzf "${pattern}" -C scripts/cli/dependencies
		;;
	*)
		echo "Unsupported archive type or unknown file extension: ${pattern}"
		echo "Please use '.zip' or '.tar.gz' (or '.tgz') files."
		exit 1
		;;
	esac

	if [[ -f "${pattern}" ]]; then
		rm "${pattern}"
	fi

	_fzf --version
}
_cmd_setVersion() {
	_checkProjectDirectory "${PWD}"

	local liferay_version

	liferay_version="$(_selectLiferayRelease)"
	_cancelIfEmpty "${liferay_version}"

	_writeLiferayVersion "${PROJECT_DIRECTORY}" "${liferay_version}"
}

#
# PUBLIC COMMAND DEFINITIONS
#

cmd_clean() {
	_checkProjectDirectory "${PWD}"

	local project_name
	project_name="$(_getComposeProjectName "${PROJECT_DIRECTORY}")"

	if _projectHasDockerImages "${project_name}"; then
		_print_warn "This will stop the Docker compose project, remove the Docker volumes, and remove the following Docker images:"
		echo ""
		printf "${C_YELLOW}%s${C_NC}\n" "$(_listDockerImages "${project_name}")"
		echo ""
	else
		_print_warn "This will stop the Docker compose project and remove the Docker volumes."
	fi

	if ! _confirm "Do you want to continue?"; then
		return
	fi

	_clean "${PROJECT_DIRECTORY}"
}
cmd_exportData() {
	_checkProjectDirectory "${PWD}"

	_print_step "Exporting container data..."

	(
		cd "${PROJECT_DIRECTORY}" || exit

		if ! ./gradlew exportContainerData --quiet; then
			exit 1
		fi

		local exportedDataRelativeDir
		exportedDataRelativeDir="$(grep lr.docker.environment.data.directory gradle-local.properties | sed "s,.*=,,g")"

		_print_success "Container data exported to ${PROJECT_DIRECTORY}/${exportedDataRelativeDir}"
	)
}
cmd_hotfix() {
	local ARGS=()
	local FLAG_SMOKE_TEST=0

	while [[ $# -gt 0 ]]; do
		case "${1}" in
		--smoke-test)
			shift && FLAG_SMOKE_TEST=1
			;;
		*)
			ARGS+=("${1}")
			shift
			;;
		esac
	done

	if [[ "${FLAG_SMOKE_TEST}" -gt 0 ]] && [[ "${ARGS[0]}" == "stop" ]]; then
		_stopHotfixSmokeTests "${ARGS[@]:1}"
		return
	fi

	if [[ "${FLAG_SMOKE_TEST}" -gt 0 ]] && [[ "${#ARGS[@]}" -gt 0 ]]; then
		_smokeTestHotfix "${ARGS[@]}"
		return
	fi

	_checkProjectDirectory "${PWD}"

	local product
	product="$(grep '^liferay.workspace.product=' "${PROJECT_DIRECTORY}/gradle.properties" | cut -d'=' -f 2)"

	local hotfixURL
	hotfixURL="$(_selectHotfixURL "${product}")"
	_cancelIfEmpty "${hotfixURL}"

	if [[ "${FLAG_SMOKE_TEST}" -gt 0 ]]; then
		_smokeTestHotfix "${product}" "${hotfixURL}"
		return
	fi

	(
		cd "${PROJECT_DIRECTORY}" || exit

		local hotfixLocalPath
		hotfixLocalPath="configs/common/patching/${hotfixURL##*/}"

		test ! -f "${hotfixLocalPath}" && _print_step "Downloading hotfix ${hotfixURL}" && curl --progress-bar "${hotfixURL}" --output "${hotfixLocalPath}"
		_writeProperty "lr.docker.environment.hotfix.urls" "${hotfixURL}" gradle.properties
	)

	_print_success "$(grep --colour=never '^lr.docker.environment.hotfix.urls=' "${PROJECT_DIRECTORY}/gradle.properties")"
}
cmd_importDLStructure() {
	_checkProjectDirectory "${PWD}"

	local sourceDir="${1}"
	local targetDir="${PROJECT_DIRECTORY}/configs/common/data/document_library"

	if [[ ! -d "${sourceDir}" ]]; then
		_print_error "Need a source directory to copy from"

		_printHelpAndExit
	fi

	if [[ -d "${targetDir}" ]] && _confirm "Remove existing ${targetDir}?"; then
		rm -rf "${targetDir}"
	fi

	_print_step "Copying file structure from ${sourceDir}"

	(
		cd "${PROJECT_DIRECTORY}" || exit

		if ! ./gradlew importDocumentLibraryStructure -PsourceDir="${sourceDir}" --console=plain --quiet --stacktrace; then
			return 1
		fi

		echo ""
		_print_step "File structure copied to ${targetDir}"
	)

}
cmd_init() {
	local ARGS=()
	local FLAG_SERVICE=0
	local FLAG_START=0

	while [[ $# -gt 0 ]]; do
		case "${1}" in
		--service)
			shift && FLAG_SERVICE=1
			;;
		--start)
			shift && FLAG_START=1
			;;
		*)
			ARGS+=("${1}")
			shift
			;;
		esac
	done

	local ticket="${ARGS[0]}"
	local liferay_version="${ARGS[1]}"

	local existing_worktree_path
	local worktree_dir
	local worktree_name

	if [[ -z "${ticket}" ]]; then
		_prompt "Ticket number: " ticket
	fi
	_cancelIfEmpty "${ticket}"

	worktree_name="lec-${ticket}"

	if [[ -z "${liferay_version}" ]]; then
		liferay_version="$(_selectLiferayRelease)"
	fi
	_cancelIfEmpty "${liferay_version}"
	_verifyLiferayVersion "${liferay_version}"

	existing_worktree_path="$(_getWorktreeDir "${worktree_name}")"

	if [[ "${existing_worktree_path}" ]]; then
		if [[ -d "${existing_worktree_path}" ]] && ! _confirm "Do you want to replace the existing project ${C_YELLOW}${worktree_name}${C_NC}? Any existing data will be removed."; then
			exit 1
		fi

		_print_step "Cleaning up left over project data..."
		_clean "${existing_worktree_path}"
		_removeWorktree "${existing_worktree_path}"
	fi

	if _git rev-parse --verify --quiet "refs/heads/${worktree_name}" >/dev/null; then
		_print_step "Deleting stale branch ${worktree_name}"
		if ! _git branch -D "${worktree_name}"; then
			exit 1
		fi
	fi

	_print_step "Creating new worktree"
	if ! _git worktree add -b "${worktree_name}" "${LEC_WORKSPACES_DIR}/${worktree_name}" HEAD; then
		exit 1
	fi

	worktree_dir="$(_getWorktreeDir "${worktree_name}")"
	echo "Workspace dir: ${worktree_dir}"

	echo
	_print_step "Writing Liferay version"

	_writeLiferayVersion "${worktree_dir}" "${liferay_version}"

	_print_success "Created new Liferay Environment Composer project at ${C_BLUE}${worktree_dir}${C_NC}"

	if [[ "${FLAG_SERVICE}" -gt 0 ]]; then
		_selectServices "${worktree_dir}"
	fi

	if [[ "${FLAG_START}" -gt 0 ]]; then
		_print_step "Starting workspace"
		_startProject "${worktree_dir}"
	fi
}
cmd_list() {
	local closest_entity
	local entity="${1}"

	if [[ -z "${entity}" ]]; then
		_print_step "Showing listable entities..."

		_listPrefixedFunctions _list_

		exit
	fi

	if ! _verifyListableEntity "${entity}"; then
		closest_entity="$(_listPrefixedFunctions _list_ | _fzf --filter "${entity}" | head -n 1)"

		if _verifyListableEntity "${closest_entity}" && _confirm "Entity \"${entity}\" is unknown. Use closest entity \"${closest_entity}\" instead?"; then
			entity="${closest_entity}"
		else
			_print_error "Cannot list ${C_YELLOW}${entity}${C_NC}. Showing listable entities..."

			_listPrefixedFunctions _list_

			exit
		fi
	fi

	_list_"${entity}"
}
cmd_ports() {
	_checkProjectDirectory "${PWD}"

	local serviceName="${1}"

	_getServicePorts "${PROJECT_DIRECTORY}" "${serviceName}"
}
cmd_remove() {
	local locator="${1}"
	local worktrees=()

	if [[ "${OPTION_PROJECT}" ]]; then
		_checkProjectDirectory

		worktrees+=("${PROJECT_DIRECTORY}")
	fi

	if [[ "${locator}" ]]; then
		local projectDir
		projectDir="$(_getProjectDir "${locator}")"

		if [[ ! -d "${projectDir}" ]]; then
			_errorExit "Cannot get a valid project for ${locator}"
		fi

		worktrees+=("${projectDir}")
	fi

	if [[ "${#worktrees[@]}" -eq 0 ]]; then
		while IFS= read -r line; do
			worktrees+=("$line")
		done < <(_listWorktrees | grep -E -v "^${LIFERAY_ENVIRONMENT_COMPOSER_HOME}$" | _selectMultiple "Choose projects to remove (Tab to select multiple)")
	fi

	_cancelIfEmpty "${worktrees[*]}"

	# shellcheck disable=SC2059
	printf "${C_BOLD}Projects to be removed:\n\n${C_RESET}"
	printf "${C_BOLD}${C_YELLOW}%s${C_RESET}\n" "${worktrees[@]}"
	echo ""

	if ! _confirm "Are you sure you want to remove them? This cannot be undone."; then
		return 1
	fi

	for worktree in "${worktrees[@]}"; do
		_print_step "Removing project ${C_YELLOW}${worktree}${C_NC}"
		_clean "${worktree}"
		_removeWorktree "${worktree}"
		echo
	done
}
cmd_restart() {
	_checkProjectDirectory "${PWD}"

	local FLAG_CLEAN=0

	while [[ $# -gt 0 ]]; do
		case "${1}" in
		--clean)
			shift && FLAG_CLEAN=1
			;;
		*)
			shift
			;;
		esac
	done

	if [[ "${FLAG_CLEAN}" -gt 0 ]]; then
		_clean "${PROJECT_DIRECTORY}"
	else
		(
			cd "${PROJECT_DIRECTORY}" || exit

			_print_step "Stopping environment ${C_BLUE}${PROJECT_DIRECTORY}${C_NC}"
			./gradlew stop

			_print_success "Done"
		)
	fi

	_print_step "Starting environment"
	if ! _startProject "${PROJECT_DIRECTORY}"; then
		exit 1
	fi

	_print_step "Printing published ports"
	_getServicePorts "${PROJECT_DIRECTORY}"

	_print_step "Tailing logs"
	_tailProjectLogs "${PROJECT_DIRECTORY}"
}
cmd_rm() {
	cmd_remove "${@}"
}
cmd_service() {
	_checkProjectDirectory "${PWD}"

	(
		cd "${PROJECT_DIRECTORY}" || exit

		_selectServices "${PROJECT_DIRECTORY}"
	)
}
cmd_share() {
	_checkProjectDirectory "${PWD}"

	local FLAG_ENCRYPT=0
	local FLAG_EXPORT=0
	local FLAG_NO_ENCRYPT=0

	while [[ $# -gt 0 ]]; do
		case "${1}" in
		--encrypt)
			shift && FLAG_ENCRYPT=1
			;;
		--export)
			shift && FLAG_EXPORT=1
			;;
		--no-encrypt)
			shift && FLAG_NO_ENCRYPT=1
			;;
		*)
			shift
			;;
		esac
	done

	if [[ "${FLAG_ENCRYPT}" -gt 0 && "${FLAG_NO_ENCRYPT}" -gt 0 ]]; then
		_errorExit "The \"--encrypt\" and \"--no-encrypt\" flags cannot be used together."
	fi

	local ENCRYPT=""

	if [[ "${FLAG_ENCRYPT}" -gt 0 ]]; then
		ENCRYPT=1
	elif [[ "${FLAG_NO_ENCRYPT}" -gt 0 ]]; then
		ENCRYPT=0
	elif [[ -n "${LEC_SHARE_ENCRYPT_MODE}" ]]; then
		case "${LEC_SHARE_ENCRYPT_MODE}" in
		1|true|yes)
			ENCRYPT=1
			;;
		0|false|no)
			ENCRYPT=0
			;;
		*)
			_errorExit "\"${LEC_SHARE_ENCRYPT_MODE}\" is not a valid value for LEC_SHARE_ENCRYPT_MODE. Use \"1\", \"true\", or \"yes\" to encrypt, or \"0\", \"false\", or \"no\" to skip encryption."
			;;
		esac
	fi

	(
		cd "${PROJECT_DIRECTORY}" || exit

		if [[ -z "${ENCRYPT}" ]]; then
			ENCRYPT=0

			if _confirm "Encrypt the workspace archive with AES-256?"; then
				ENCRYPT=1
			fi
		fi

		local password
		local password_confirmation

		if [[ "${ENCRYPT}" -gt 0 ]]; then
			if ! _is_program 7z; then
				_errorExit "The 7z CLI must be installed in order to encrypt workspace archives. Follow the install instructions at https://7-zip.org/download.html."
			fi

			_print_step "Create a password in 1Password and paste it below."

			while true; do
				if ! _promptSecret "Password: " password; then
					_cancel
				fi

				if [[ -z "${password}" ]]; then
					_print_warn "Password cannot be empty."

					continue
				fi

				if ! _promptSecret "Confirm password: " password_confirmation; then
					_cancel
				fi

				if [[ "${password}" != "${password_confirmation}" ]]; then
					_print_warn "Passwords do not match."

					continue
				fi

				break
			done
		fi

		if [[ "${FLAG_EXPORT}" -gt 0 ]]; then
			_print_step "Exporting container data..."

			if ! ./gradlew exportContainerData --quiet; then
				exit 1
			fi
		fi

		if [[ "${ENCRYPT}" -gt 0 ]]; then
			_print_step "Zipping and encrypting workspace..."
		else
			_print_step "Zipping up workspace..."
		fi

		if ! ./gradlew shareWorkspace -ParchivePassword="${password}" | grep -E "Workspace zip|workspace archive"; then
			exit 1
		fi

		_print_success "Workspace saved"
	)
}
cmd_start() {
	_checkProjectDirectory "${PWD}"

	_print_step "Starting environment"
	if ! _startProject "${PROJECT_DIRECTORY}"; then
		exit 1
	fi

	_print_step "Printing published ports"
	_getServicePorts "${PROJECT_DIRECTORY}"

	_print_step "Tailing logs"
	_tailProjectLogs "${PROJECT_DIRECTORY}"
}
cmd_stop() {
	_checkProjectDirectory "${PWD}"

	(
		cd "${PROJECT_DIRECTORY}" || exit

		_print_step "Stopping environment ${C_BLUE}${PROJECT_DIRECTORY}${C_NC}"
		./gradlew stop
	)
}
_stopHotfixSmokeTests() {
	local containers=("${@}")

	if [[ "${#containers[@]}" -eq 0 ]]; then
		local name

		while read -r name; do
			containers+=("${name}")
		done < <(docker ps -a --filter "label=lec.hotfix.smoke-test=true" --format "{{.Names}}")
	fi

	if [[ "${#containers[@]}" -eq 0 ]]; then
		_print_success "There are no hotfix smoke test containers"
		return
	fi

	local container

	for container in "${containers[@]}"; do
		if [[ "$(docker inspect --format '{{index .Config.Labels "lec.hotfix.smoke-test"}}' "${container}" 2>/dev/null)" != "true" ]]; then
			_errorExit "${container} is not a hotfix smoke test container"
		fi

		_print_step "Removing ${container}"
		docker rm -f "${container}" >/dev/null
	done

	_print_success "Done"
}
_smokeTestHotfix() {
	local hotfix_source
	local version

	if [[ $# -eq 1 ]]; then
		hotfix_source="${1}"
		version="$(grep -oE "20[0-9]{2}\.q[1-4]\.[0-9]+(-lts)?" <<<"${hotfix_source}" | head -n 1)"
	elif [[ $# -eq 2 ]]; then
		version="${1}"
		hotfix_source="${2}"
	fi

	if [[ -z "${version}" ]] || [[ "${hotfix_source}" != *.zip ]]; then
		_errorExit "Usage: lec hotfix --smoke-test [<version>] <hotfix>, for example: lec hotfix --smoke-test liferay-dxp-2026.q2.6-hotfix-24.zip"
	fi

	if [[ ! -f "${hotfix_source}" ]] && [[ "${hotfix_source}" != http*://* ]]; then
		local hotfix_version
		hotfix_version="$(grep -oE "20[0-9]{2}\.q[1-4]\.[0-9]+(-lts)?" <<<"${hotfix_source}" | head -n 1)"

		if [[ -z "${hotfix_version}" ]]; then
			_errorExit "${hotfix_source} is not a local file, and its name does not include a quarterly version to build its URL"
		fi

		hotfix_source="https://hotfixes.liferay.com/${hotfix_version}/$(basename "${hotfix_source}")"
	fi

	if ! docker info &>/dev/null; then
		_errorExit "Docker is not running"
	fi

	local hotfix_id
	hotfix_id="$(basename "${hotfix_source}" .zip | grep -oE "hotfix-[0-9]+(-[0-9]+)?")"

	if [[ -z "${hotfix_id}" ]]; then
		_errorExit "Cannot get the hotfix ID from ${hotfix_source}"
	fi

	local release_key
	release_key="$(_resolveReleaseKey "${version}")"

	if [[ -z "${release_key}" ]]; then
		_errorExit "'${version}' is not a valid Liferay version"
	fi

	local image_tag="${release_key#dxp-}"

	if [[ "${image_tag}" == 7.4-u* ]]; then
		image_tag="7.4.13-u${image_tag#7.4-u}"
	fi

	local container="lec-${hotfix_id}-on-${image_tag}"

	if docker container inspect "${container}" &>/dev/null; then
		_errorExit "Container ${container} already exists. Remove it with: docker rm -f ${container}"
	fi

	local work_dir="${LIFERAY_WORKSPACE_HOME}/hotfix-tests/${container}"
	local hotfix_file
	hotfix_file="${work_dir}/liferay/patching/$(basename "${hotfix_source}")"

	mkdir -p "${work_dir}/liferay/patching"

	if [[ -f "${hotfix_source}" ]]; then
		cp "${hotfix_source}" "${hotfix_file}"
	elif [[ ! -s "${hotfix_file}" ]]; then
		_print_step "Downloading ${hotfix_source}"

		if ! curl --fail --location --progress-bar --output "${hotfix_file}" "${hotfix_source}"; then
			rm -f "${hotfix_file}"
			_errorExit "Cannot download ${hotfix_source}"
		fi
	fi

	_print_step "Pulling liferay/dxp:${image_tag}"
	if ! docker pull --quiet "liferay/dxp:${image_tag}" >/dev/null; then
		_errorExit "Cannot pull liferay/dxp:${image_tag}"
	fi

	_print_step "Starting ${container}"
	if ! docker create --label lec.hotfix.smoke-test=true --name "${container}" --publish "127.0.0.1::8080" "liferay/dxp:${image_tag}" >/dev/null ||
		! docker cp "${work_dir}/liferay" "${container}:/mnt/" >/dev/null ||
		! docker start "${container}" >/dev/null; then
		_errorExit "Cannot start ${container}"
	fi

	local elapsed=0
	local log_file="${work_dir}/startup.log"
	local start_time
	local status="TIMEOUT"

	start_time="$(date +%s)"

	while [[ "${elapsed}" -lt 1500 ]]; do
		if [[ "$(docker inspect --format '{{.State.Running}}' "${container}")" != "true" ]]; then
			status="EXITED"
			break
		fi

		if docker logs "${container}" 2>&1 | grep -q "Server startup in"; then
			status="STARTED"
			break
		fi

		sleep 5

		elapsed="$(($(date +%s) - start_time))"
	done

	elapsed="$(($(date +%s) - start_time))"

	docker logs "${container}" >"${log_file}" 2>&1

	_print_step "Startup: ${status} after ${elapsed}s"

	local result=0

	if [[ "${status}" == "STARTED" ]]; then
		_checkHotfix "${container}" "${hotfix_id}" "${log_file}"
		result=$?
	else
		_print_step "Last 60 log lines"
		tail -n 60 "${log_file}"

		echo
		_print_error "VERDICT: KO (the portal did not start)"
		result=1
	fi

	echo "Image: liferay/dxp:${image_tag}"
	echo "Container: ${container}"
	echo "Log: ${log_file}"
	echo "Stop it with: lec hotfix --smoke-test stop ${container}"

	local host_port
	host_port="$(docker port "${container}" 8080 2>/dev/null | head -n 1)"

	if [[ -n "${host_port}" ]]; then
		echo
		_print_success "Open the portal: http://localhost:${host_port##*:}"
	fi

	return "${result}"
}
cmd_update() {
	local current_tag
	local latest_tag
	local remote
	local tag_branch
	local upstream_repo_owner=liferay

	local FLAG_UNSTABLE=0

	while [[ $# -gt 0 ]]; do
		case "${1}" in
		--unstable)
			shift && FLAG_UNSTABLE=1
			;;
		*)
			shift
			;;
		esac
	done

	remote="$(_git remote -v | grep "\b${upstream_repo_owner}/liferay-environment-composer\b" | grep -F '(fetch)' | awk '{print $1}' | head -n1)"
	if [[ -z "${remote}" ]]; then
		_print_warn "No valid remote repository was found to update from."
		if _confirm "Do you want to add ${upstream_repo_owner}/liferay-environment-composer as a remote?"; then
			_git remote add upstream git@github.com:${upstream_repo_owner}/liferay-environment-composer.git

			remote=upstream
		fi
	fi
	if [[ -z "${remote}" ]]; then
		_print_error "No valid remote found"

		cat <<-EOF
			Please set "${upstream_repo_owner}/liferay-environment-composer" as a remote in the "${LEC_REPO_ROOT}" repository like this:

			  cd ${LEC_REPO_ROOT}
			  git remote add upstream git@github.com:${upstream_repo_owner}/liferay-environment-composer.git

		EOF

		exit 1
	fi

	_print_step "Checking for updates..."

	if [[ "${FLAG_UNSTABLE}" -gt 0 ]]; then
		_git fetch "${remote}" master

		if ! _git rebase "${remote}/master" master; then
			_errorExit "Could not update master branch at ${LEC_REPO_ROOT}"
		fi

		_print_step "Checking out master branch"
		_git checkout master

		return
	fi

	_git fetch "${remote}" --tags

	current_tag="$(_git describe --tags 2>/dev/null)"
	latest_tag="$(_git tag --list 'v*' | sort -V | tail -1)"

	if [[ "${current_tag}" == "${latest_tag}" ]]; then
		_print_success "Current version ${C_BLUE}${current_tag}${C_NC} is up to date"

		return
	fi

	tag_branch="release-${latest_tag}"

	_print_step "Updating to newer version ${C_BLUE}${latest_tag}${C_NC}..."

	if ! _git branch --format='%(refname:short)' | grep -q -e "^${tag_branch}$"; then
		_git branch "${tag_branch}" "tags/${latest_tag}"
	fi

	if ! _git checkout "${tag_branch}"; then
		_errorExit "Could not checkout out updated Git brannch, please make sure the main repository at ${C_YELLOW}${LEC_REPO_ROOT}${C_NC} does not contain any changes."
	fi

	_print_success "Updated to newer version ${C_BLUE}${latest_tag}${C_NC}"
}
cmd_version() {
	_git describe --tags --abbrev=0 2>/dev/null
}

#
# GO
#

_check_dependencies

COMMAND=""
OPTION_PROJECT=""
REST_ARGS=()

while [[ $# -gt 0 ]]; do
	case "${1}" in
	-p | --project)
		OPTION_PROJECT="${2}"
		[[ "${2}" ]] || _errorExit "${1} requires a value"
		shift
		shift
		;;
	*)
		if [[ -z "${COMMAND}" ]]; then
			COMMAND="${1}"
		else
			REST_ARGS+=("${1}")
		fi
		shift
		;;
	esac
done

#
# Helper function to check for a valid project directory.
#
# It resolves the locator into a global PROJECT_DIRECTORY variable.
# It prioritizes the explicitly provided -p/--project flag (OPTION_PROJECT).
# If no flag is provided, it uses the first argument ($1) as a fallback.
# It will exit with an error if no valid project can be determined.
#
_checkProjectDirectory() {
	local locator="${OPTION_PROJECT:-$1}"

	PROJECT_DIRECTORY="$(_getProjectDir "${locator}")"

	test -d "${PROJECT_DIRECTORY}" || _errorExit "Cannot get a valid project for ${locator}"

	echo "Project directory: ${C_BOLD}${PROJECT_DIRECTORY}${C_RESET}" 1>&2
}

if [[ -z "${COMMAND}" ]]; then
	_printHelpAndExit
fi

PRIVATE_COMMAND="_cmd_${COMMAND}"
if [[ $(type -t "${PRIVATE_COMMAND}") == function ]]; then
	"${PRIVATE_COMMAND}" "${REST_ARGS[@]}"
	exit
fi

if ! _verifyCommand "${COMMAND}"; then
	CLOSEST_COMMAND="$(_getClosestCommand "${COMMAND}")"

	if _verifyCommand "${CLOSEST_COMMAND}" && _confirm "Command \"${COMMAND}\" is unknown. Use closest command \"${CLOSEST_COMMAND}\"?"; then
		COMMAND="${CLOSEST_COMMAND}"
	fi
fi

if ! _verifyCommand "${COMMAND}"; then
	_print_error "Invalid command: \"${COMMAND}\" "
	echo
	_printHelpAndExit
fi

"cmd_${COMMAND}" "${REST_ARGS[@]}"
