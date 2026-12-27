# GPU, first stage (AGPL-3.0-or-later)

`Adreno750.sys` from [TB710FU-WOA](https://github.com/deinthoedoka/TB710FU-WOA) with the TB710FU panel code taken out
(`port_gpu.py`). No user-mode drivers yet, so **no game acceleration**: this stage only shows whether the kernel driver
starts and brings up the GPU. It has not been run on the tablet.

Undo if Windows shows a black screen or a blue screen at start: boot Linux, mount the Windows partition and rename
`Windows/System32/drivers/Adreno750.sys` (any other name). Windows then falls back to the basic display driver.
A copy of the file may also sit under `Windows/System32/DriverStore/FileRepository/adreno750.inf_*`.
