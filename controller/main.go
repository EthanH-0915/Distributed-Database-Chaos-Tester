// Command controller turns a fault such as "isolate etcd-0" into drop rules and
// sends them to the agent on each node.
package main

import (
	"fmt"
	"os"
)

func main() {
	fmt.Fprintln(os.Stderr, "controller: not implemented yet (milestone 2)")
	os.Exit(1)
}
