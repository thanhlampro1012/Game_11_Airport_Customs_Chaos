# AGENTS.md — `Game_11_Airport_Customs_Chaos`

- 100% Luau `--!strict`, 0 `any`, 0 API cũ (`wait/spawn/delay/BodyVelocity/BodyGyro`).
- Map 3D `Workspace.AirportCustomsMap`: `XrayConveyor`, `XrayGlowScreen`, `SuitcaseProp`, `OfficerDesk`, `SirenLight`, `DetainChute`, `BoardingGatePad`, `TerminalSpawn`.
- RemoteEvents (`ReplicatedStorage.AirportCustomsRemotes`): `SubmitBag`, `OfficerDecision`, `SwitchRole`, `ShopAction`, `MonetizeRequest`, `SetLanguage`, `StateSync`, `ToastNotify`.
- Sau mỗi chỉnh sửa chạy `python tools/build_roblox_artifacts.py && python tools/verify_project.py`.
