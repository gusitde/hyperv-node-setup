# Install-HVMocks: every command of the product that touches the machine is mocked against the world.
# Call it from BeforeEach (after Reset-HV). It only calls the area functions, one file each:
#   Mocks.Console (asking and printing), Mocks.Files (paths and files), Mocks.Storage, Mocks.System,
#   Mocks.Network, Mocks.HyperV (host), Mocks.VM, Mocks.Cluster.
# A Mock made inside a helper function that BeforeEach calls is registered for that test, as if it stood in BeforeEach.
# ASCII only.

function global:Install-HVMocks {
    Install-HVMocksConsole
    Install-HVMocksFiles
    Install-HVMocksStorage
    Install-HVMocksSystem
    Install-HVMocksNetwork
    Install-HVMocksSwitch
    Install-HVMocksHostCards
    Install-HVMocksHyperV
    Install-HVMocksVM
    Install-HVMocksVMDevices
    Install-HVMocksCluster
    Install-HVMocksPrereq
}
