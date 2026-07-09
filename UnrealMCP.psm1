$global:UnrealMcpUrl = "http://127.0.0.1:8000/mcp"
$global:UnrealMcpSessionId = $null

function Connect-UnrealMcp {
    $initBody = @{ jsonrpc = "2.0"; id = 1; method = "initialize"; params = @{ protocolVersion = "2024-11-05"; capabilities = @{}; clientInfo = @{ name = "antigravity"; version = "1.0.0" } } } | ConvertTo-Json -Depth 5
    $req = [System.Net.WebRequest]::Create($global:UnrealMcpUrl)
    $req.Method = "POST"
    $req.ContentType = "application/json"
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($initBody)
    $req.ContentLength = $bytes.Length
    $stream = $req.GetRequestStream(); $stream.Write($bytes, 0, $bytes.Length); $stream.Close()
    
    $res = $req.GetResponse()
    $global:UnrealMcpSessionId = $res.Headers["Mcp-Session-Id"]
    $res.Close()

    $initializedBody = @{ jsonrpc = "2.0"; method = "notifications/initialized" } | ConvertTo-Json -Depth 5
    Invoke-RestMethod -Uri $global:UnrealMcpUrl -Method POST -Headers @{ "Mcp-Session-Id" = $global:UnrealMcpSessionId } -Body $initializedBody -ContentType "application/json" | Out-Null
}

function Invoke-UECall {
    param([string]$ToolName, [hashtable]$Arguments = @{}, [string]$Toolset = "")
    if (-not $global:UnrealMcpSessionId) { Connect-UnrealMcp }

    if ($Toolset -eq "") {
        $cmdBody = @{ jsonrpc = "2.0"; id = 2; method = "tools/call"; params = @{ name = $ToolName; arguments = $Arguments } }
    } else {
        $cmdBody = @{ jsonrpc = "2.0"; id = 2; method = "tools/call"; params = @{ name = "call_tool"; arguments = @{ toolset_name = $Toolset; tool_name = $ToolName; arguments = $Arguments } } }
    }
    
    $req2 = [System.Net.WebRequest]::Create($global:UnrealMcpUrl)
    $req2.Method = "POST"
    $req2.ContentType = "application/json"
    $req2.Headers.Add("Mcp-Session-Id", $global:UnrealMcpSessionId)
    $bytes2 = [System.Text.Encoding]::UTF8.GetBytes((ConvertTo-Json $cmdBody -Depth 10))
    $req2.ContentLength = $bytes2.Length
    $stream2 = $req2.GetRequestStream(); $stream2.Write($bytes2, 0, $bytes2.Length); $stream2.Close()
    
    $res2 = $req2.GetResponse(); $reader = New-Object System.IO.StreamReader($res2.GetResponseStream())
    $output = ""; while ($reader.Peek() -ge 0) { $line = $reader.ReadLine(); if ($line -match "^data: (.*)") { $output = $matches[1]; break } }
    $reader.Close(); $res2.Close()
    
    $json = $output | ConvertFrom-Json
    if ($json.result.isError) { throw $json.result.content[0].text }
    
    $text = $json.result.content[0].text
    try {
        $parsed = $text | ConvertFrom-Json
        if ($parsed -and $parsed.PSobject.Properties.Match("returnValue").Count -gt 0) {
            return $parsed.returnValue
        }
        return $parsed
    } catch {
        return $text
    }
}

function Get-UEGraphs { param([string]$Blueprint) Invoke-UECall -Toolset "editor_toolset.toolsets.blueprint.BlueprintTools" -ToolName "list_graphs" -Arguments @{ blueprint = @{ refPath = $Blueprint } } }
function Get-UEGraphDSL { param([string]$Graph) return Invoke-UECall -Toolset "editor_toolset.toolsets.blueprint.BlueprintTools" -ToolName "read_graph_dsl" -Arguments @{ graph = @{ refPath = $Graph } } }
function Find-UENodeTypes { param([string]$Query) Invoke-UECall -Toolset "editor_toolset.toolsets.blueprint.BlueprintTools" -ToolName "find_node_types" -Arguments @{ query = $Query } }
function Get-UENodeTypePins { param([string]$TypeId) Invoke-UECall -Toolset "editor_toolset.toolsets.blueprint.BlueprintTools" -ToolName "get_node_type_pins" -Arguments @{ type_id = $TypeId } }
function Set-UEGraphDSL { param([string]$Graph, [string]$DSL) Invoke-UECall -Toolset "editor_toolset.toolsets.blueprint.BlueprintTools" -ToolName "write_graph_dsl" -Arguments @{ graph = @{ refPath = $Graph }; dsl_code = $DSL } }
function Get-UEDocs { Invoke-UECall -Toolset "editor_toolset.toolsets.blueprint.BlueprintTools" -ToolName "get_graph_dsl_docs" }

Export-ModuleMember -Function Connect-UnrealMcp, Invoke-UECall, Get-UEGraphs, Get-UEGraphDSL, Find-UENodeTypes, Get-UENodeTypePins, Set-UEGraphDSL, Get-UEDocs
