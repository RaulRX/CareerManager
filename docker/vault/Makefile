# Local Vault operations. Runbook: docs/vault-agent-secret-id.md
# From the project root:  make -C docker/vault            (lists the targets)
#                         make -C docker/vault <target>
# Secrets are always typed at Vault's hidden prompt: never pass them as make variables.

SHELL := sh
MAKEFLAGS += --no-print-directory
.DEFAULT_GOAL := help
SCRIPTS := $(dir $(lastword $(MAKEFILE_LIST)))scripts

# Variables given on the command line (user=..., role=..., policy=...) reach the scripts as environment variables

.PHONY: help
help: ## List the available targets
	@awk -F ':.*## ' '/^[a-z-]+:.*## / { printf "  %-18s %s\n", $$1, $$2 }' $(firstword $(MAKEFILE_LIST))

##### Server #####

.PHONY: status
status: ## Vault state, current session and last vault-agent logs
	@sh $(SCRIPTS)/status.sh

.PHONY: unseal
unseal: ## Unseal Vault (asks for the 3 unseal keys, one by one)
	@sh $(SCRIPTS)/unseal.sh

##### Session (stored inside the vault container until it is recreated) #####

.PHONY: login
login: ## Log in as a userpass user: user=<name> (asked if omitted)
	@sh $(SCRIPTS)/login.sh

.PHONY: login-root
login-root: ## Log in with the root token
	@sh $(SCRIPTS)/login-root.sh

.PHONY: logout
logout: ## Close the current session (a root token is only forgotten, never revoked)
	@sh $(SCRIPTS)/logout.sh

##### AppRoles and secret-ids #####

.PHONY: approle-list
approle-list: ## List the defined AppRoles
	@sh $(SCRIPTS)/approle-list.sh

.PHONY: approle-show
approle-show: ## Show the configuration of an AppRole and its secret-id accessors: role=<name> (asked if omitted)
	@sh $(SCRIPTS)/approle-show.sh

.PHONY: approle-unlock
approle-unlock: ## Guided: check whether an AppRole is locked and unlock it: role=<name> (asked if omitted)
	@sh $(SCRIPTS)/approle-unlock.sh

.PHONY: secret-id-expiry
secret-id-expiry: ## Show the secret-id accessors of an AppRole and when they expire: role=<name> (asked if omitted)
	@sh $(SCRIPTS)/secret-id-expiry.sh

.PHONY: secret-id-renew
secret-id-renew: ## Guided: replace the infra-agent secret-id, step by step (stop, revoke, create, start)
	@sh $(SCRIPTS)/secret-id-renew.sh

.PHONY: secret-id-revoke
secret-id-revoke: ## Guided: revoke one secret-id, never the last one: role=<name> (asked if omitted)
	@sh $(SCRIPTS)/secret-id-revoke.sh

##### Policies #####

.PHONY: policy-list
policy-list: ## List the defined policies
	@sh $(SCRIPTS)/policy-list.sh

.PHONY: policy-show
policy-show: ## Show the rules of a policy: policy=<name> (asked if omitted)
	@sh $(SCRIPTS)/policy-show.sh
