package deploy

import "github.com/homelab-selfuryon/platform-kit/app"

// Must be rejected: the app port is the metrics port
app.#App & {
	name:    "x"
	team:    "t"
	port:    9090
	metrics: true
}
