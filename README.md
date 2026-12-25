# actions-sandbox

Throwaway: live tests of [Vendetta](https://github.com/vendetta-corp/vendetta) agents on GitHub
Actions ([#861](https://github.com/vendetta-corp/vendetta/issues/861)).

`probe.yml` checks, with no login and no secret, what a runner can do: hide a workflow input, run a
worker, join a coordinator, start an agent, and tell how it ended.

`vendetta.yml` is a project's own workflow, with Vendetta's GitHub action copied into `integrations/`
and a coordinator on the runner (`test/coordinator.sh`). The run's name says how its agent ends
(`test/drive.sh`): `github-done`, `github-stopped`, `github-killed`, `github-quick`, `github-failed`,
`github-two`, `github-cancel`; `github-noreach` finds no coordinator, and any other name gets no agent.
