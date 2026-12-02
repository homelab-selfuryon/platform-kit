package deploy

import "github.com/homelab-selfuryon/platform-kit/app"

// Must be rejected: METRICS_PORT is set by the platform
app.#App & {
	name: "x"
	team: "t"
	env: METRICS_PORT: "1"
}
