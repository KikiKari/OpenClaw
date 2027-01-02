# abstraction-provenance: {"artifact_sha256": "d0f518c866e7e7e4b71cd2022361b408c7e7dfd0a8dc9f3dba6b31840da3fe1e", "source_sha256": "80fb41830292247b22396e1ca3bcd79cd36f7eb3c3c3119cc91ddbcefc4c3748", "target_language": "python"}
# index.mjs — portiert nach python
# Quelle: javascript, Manager: index.mjs
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

"""Abstractions Transport plugin entry point."""

from __future__ import annotations

import os
from typing import Any

from openclaw.plugin_sdk.plugin_entry import define_plugin_entry

from gateway_route import command_name, create_gateway_handler
from node_command import create_node_command

local = create_node_command(
    node=os.environ["ABSTRACTIONS_NODE"],
    python=os.environ["ABSTRACTIONS_PYTHON"],
    worker=os.environ["ABSTRACTIONS_WORKER"],
)


@define_plugin_entry(
    id="abstractions-transport",
    name="Abstractions Transport",
    description="Send complete translation jobs over paired-node duplex transport",
    node_host_commands=[local],
)
def register(api: Any) -> None:
    api.register_node_invoke_policy(
        commands=[command_name],
        dangerous=True,
        handle=lambda ctx: ctx.invoke_node(),
    )
    api.register_http_route(
        path="/plugins/abstractions-transport",
        auth="gateway",
        match="exact",
        handler=create_gateway_handler(api, local),
    )
