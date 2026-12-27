# cpp.alpine-agent-executor

C++23 implementation of the Alpine Agent virtio-serial command
executor. It is designed to implement the same JSONL protocol and
behavior as rust.alpine-agent-executor.

The executor discovers a named virtio-serial port, validates host
requests, launches commands without an implicit shell, streams
stdout/stderr, records audit events and per-run artifacts, enforces
timeouts, and recovers after device hotplug.

See docs/PROTOCOL.md for the wire contract.
