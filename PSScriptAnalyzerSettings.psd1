@{
    Severity     = @('Error', 'Warning')
    ExcludeRules = @(
        # 安装/卸载脚本是给人看的一次性 CLI，Write-Host 才符合预期体验
        'PSAvoidUsingWriteHost'
    )
}
