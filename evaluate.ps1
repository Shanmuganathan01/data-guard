# DataGuard - Automated Evaluation Script
# Runs all policy combinations repeatedly, measures correctness + latency + throughput

$GUARDIAN = "http://localhost:30080"
$REPEATS = 20   # how many times to repeat the full test matrix

$testCases = @(
    @{ subject = "payment-service";   target = "payments-db"; operation = "READ";  expected = "ALLOW" }
    @{ subject = "payment-service";   target = "patient-db";  operation = "READ";  expected = "DENY"  }
    @{ subject = "health-service";    target = "patient-db";  operation = "WRITE"; expected = "ALLOW" }
    @{ subject = "health-service";    target = "payments-db"; operation = "READ";  expected = "DENY"  }
    @{ subject = "analytics-service"; target = "metrics-db";  operation = "READ";  expected = "ALLOW" }
    @{ subject = "analytics-service"; target = "patient-db";  operation = "READ";  expected = "DENY"  }
)

$results = @()
$latencies = @()
$correct = 0
$total = 0

Write-Host "Running $($testCases.Count) test cases x $REPEATS repeats = $($testCases.Count * $REPEATS) total requests..." -ForegroundColor Cyan
Write-Host ""

for ($r = 1; $r -le $REPEATS; $r++) {
    foreach ($tc in $testCases) {
        $body = @{ subject = $tc.subject; target = $tc.target; operation = $tc.operation } | ConvertTo-Json
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        try {
            $resp = Invoke-RestMethod -Uri "$GUARDIAN/check" -Method POST -Body $body -ContentType "application/json"
            $actual = $resp.result
        } catch {
            $actual = "DENY"   # 403 throws in PowerShell -> treat as DENY
        }
        $sw.Stop()
        $latencies += $sw.Elapsed.TotalMilliseconds
        $total++
        $pass = ($actual -eq $tc.expected)
        if ($pass) { $correct++ }
        $results += [PSCustomObject]@{
            Repeat = $r; Subject = $tc.subject; Target = $tc.target; Operation = $tc.operation
            Expected = $tc.expected; Actual = $actual; Pass = $pass; Ms = [Math]::Round($sw.Elapsed.TotalMilliseconds,2)
        }
    }
    Write-Host "." -NoNewline
}
Write-Host ""
Write-Host ""

# ── Summary ──
$accuracy = [Math]::Round(($correct / $total) * 100, 2)
$avgLatency = [Math]::Round(($latencies | Measure-Object -Average).Average, 2)
$minLatency = [Math]::Round(($latencies | Measure-Object -Minimum).Minimum, 2)
$maxLatency = [Math]::Round(($latencies | Measure-Object -Maximum).Maximum, 2)
$throughput = [Math]::Round(1000 / $avgLatency, 1)
$failures = $results | Where-Object { -not $_.Pass }

Write-Host "===================== EVALUATION SUMMARY =====================" -ForegroundColor Green
Write-Host "Total requests sent      : $total"
Write-Host "Correct decisions        : $correct"
Write-Host "Accuracy                 : $accuracy %"
Write-Host "Average latency          : $avgLatency ms"
Write-Host "Min / Max latency        : $minLatency ms / $maxLatency ms"
Write-Host "Approx. throughput       : $throughput requests/sec"
Write-Host "Failed test cases        : $($failures.Count)"
Write-Host "================================================================"
Write-Host ""

if ($failures.Count -gt 0) {
    Write-Host "FAILURES:" -ForegroundColor Red
    $failures | Format-Table Repeat, Subject, Target, Operation, Expected, Actual -AutoSize
}

# Export full results to CSV for the report
$results | Export-Csv -Path "evaluation_results.csv" -NoTypeInformation
Write-Host "Full results saved to evaluation_results.csv"
