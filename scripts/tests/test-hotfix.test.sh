#!/bin/bash

load helpers/setup

_smokeTestHotfix() {
	local container="${1}"
	shift

	if docker container inspect "${container}" &>/dev/null; then
		skip "Container ${container} already exists"
	fi

	TEST_HOTFIX_CONTAINER="${container}"

	run _lec hotfix --smoke-test "${@}"
}

setup_file() {
	BATS_TEST_NAME_PREFIX="Test hotfix: "
	export BATS_TEST_NAME_PREFIX

	common_setup_file
}

setup() {
	common_setup

	export LEC_COLORS_DISABLED=1
}

teardown() {
	local container

	for container in "${TEST_HOTFIX_CONTAINER}" "${TEST_OTHER_CONTAINER}"; do
		if [[ -n "${container}" ]]; then
			docker rm -f "${container}" &>/dev/null

			rm -rf "${HOME}/.liferay/workspace/hotfix-tests/${container}"
		fi
	done

	common_teardown
}

@test "Pass for a quarterly hotfix given by name" {
	_debug "RUNNING ${BATS_TEST_NAME}"

	_smokeTestHotfix lec-hotfix-24-on-2026.q2.6 liferay-dxp-2026.q2.6-hotfix-24.zip

	assert_success
	assert_output --partial "Stop it with: lec hotfix --smoke-test stop lec-hotfix-24-on-2026.q2.6"
	assert_output --regexp "Open the portal: http://localhost:[0-9]+"
	assert_output --partial "[OK] Hotfix installed: hotfix-24"
	assert_output --partial "[OK] ds:unsatisfied is empty"
	assert_output --partial "[OK] upgrade:check is empty"
	assert_output --partial "VERDICT: OK"
}

@test "Pass for a quarterly hotfix whose log only reports the installer output" {
	_debug "RUNNING ${BATS_TEST_NAME}"

	_smokeTestHotfix lec-hotfix-96-on-2024.q3.5 https://hotfixes.liferay.com/2024.q3.5/liferay-dxp-2024.q3.5-hotfix-96.zip

	assert_success
	assert_output --partial "[OK] Hotfix installed: hotfix-96"
	assert_output --partial "VERDICT: OK"
}

@test "Fail for a hotfix of a different version" {
	_debug "RUNNING ${BATS_TEST_NAME}"

	_smokeTestHotfix lec-hotfix-24-on-2026.q2.5 2026.q2.5 liferay-dxp-2026.q2.6-hotfix-24.zip

	assert_failure
	assert_output --partial "[KO] hotfix-24 is not in the installed patches"
	assert_output --partial "VERDICT: KO"
}

@test "Stop removes only hotfix smoke test containers" {
	_debug "RUNNING ${BATS_TEST_NAME}"

	local container
	container="lec-hotfix-bats-${BATS_TEST_NUMBER}-$(_timestamp)"

	local other_container="${container}-other"

	TEST_HOTFIX_CONTAINER="${container}"
	TEST_OTHER_CONTAINER="${other_container}"

	docker create --label lec.hotfix.smoke-test=true --name "${container}" busybox:latest >/dev/null
	docker create --name "${other_container}" busybox:latest >/dev/null

	local work_dir="${HOME}/.liferay/workspace/hotfix-tests/${container}"

	mkdir -p "${work_dir}"

	run _lec hotfix --smoke-test stop "${other_container}"

	assert_failure
	assert_output --partial "${other_container} is not a hotfix smoke test container"

	run _lec hotfix --smoke-test stop "${container}"

	assert_success

	local remaining
	remaining="$(docker ps -a --filter "name=^${container}" --format "{{.Names}}")"

	if [[ "${remaining}" != "${other_container}" ]]; then
		_debug "[FAILED] unexpected containers left: ${remaining}"
		return 1
	fi

	if [[ -d "${work_dir}" ]]; then
		_debug "[FAILED] the work folder was not removed: ${work_dir}"
		return 2
	fi
}

@test "Stop without a container also removes folders whose container no longer exists" {
	_debug "RUNNING ${BATS_TEST_NAME}"

	if [[ -n "$(docker ps -a --quiet --filter "label=lec.hotfix.smoke-test=true")" ]]; then
		skip "Hotfix smoke test containers exist, and stop without a container would remove them"
	fi

	local container
	container="lec-hotfix-bats-${BATS_TEST_NUMBER}-$(_timestamp)"

	TEST_OTHER_CONTAINER="${container}-other"

	docker create --name "${TEST_OTHER_CONTAINER}" busybox:latest >/dev/null

	local tests_dir="${BATS_TEST_TMPDIR}/.liferay/workspace/hotfix-tests"

	mkdir -p "${tests_dir}/${container}/liferay/patching" "${tests_dir}/${TEST_OTHER_CONTAINER}"

	DOCKER_CONFIG="${DOCKER_CONFIG:-${HOME}/.docker}" HOME="${BATS_TEST_TMPDIR}" run _lec hotfix --smoke-test stop

	assert_success
	assert_output --partial "Removing the folder of ${container}"

	if [[ -d "${tests_dir}/${container}" ]]; then
		_debug "[FAILED] the orphan folder was not removed"
		return 1
	fi

	if [[ ! -d "${tests_dir}/${TEST_OTHER_CONTAINER}" ]]; then
		_debug "[FAILED] the folder of an existing container was removed"
		return 2
	fi
}

@test "Fail for a hotfix name without a version" {
	_debug "RUNNING ${BATS_TEST_NAME}"

	run _lec hotfix --smoke-test liferay-hotfix-7552-7413.zip

	assert_failure
	assert_output --partial "Usage: lec hotfix --smoke-test"
}

@test "Fail for a hotfix name without a version, even under a folder named after one" {
	_debug "RUNNING ${BATS_TEST_NAME}"

	run _lec hotfix --smoke-test /tmp/2024.q3.5/liferay-hotfix-7552-7413.zip

	assert_failure
	assert_output --partial "Usage: lec hotfix --smoke-test"
}

@test "Fail for a damaged hotfix zip before starting a container" {
	_debug "RUNNING ${BATS_TEST_NAME}"

	local hotfix_file="${BATS_TEST_TMPDIR}/liferay-dxp-2026.q2.6-hotfix-999999.zip"

	TEST_HOTFIX_CONTAINER="lec-hotfix-999999-on-2026.q2.6"

	head -c 100000 /dev/urandom >"${hotfix_file}"

	run _lec hotfix --smoke-test "${hotfix_file}"

	assert_failure
	assert_output --partial "${hotfix_file} is not a valid zip file"
	refute_output --partial "Pulling liferay/dxp"
}