<#
.SYNOPSIS
PowerShell runner for standalone skill repository sql-vector-pgvector-hybrid-search.
#>
[CmdletBinding()]
param(
    [ValidateSet('Info', 'Checklist', 'Template', 'Validate', 'InstallLocal', 'Playbook')]
    [string]$Mode = 'Info',
    [string]$Path = '',
    [string]$TargetDir = '.agents/skills/sql-vector-pgvector-hybrid-search'
)

$ErrorActionPreference = 'Stop'
$SkillId = '060'
$SkillSlug = 'sql-vector-pgvector-hybrid-search'
$RepoUrl = 'https://github.com/vbc-official/sql-vector-pgvector-hybrid-search.git'

$RequiredInputs = @(
    @{ Field = 'Embedding Model & Dimensions'; Detail = 'Vector dimensions (e.g., 384, 768, 1536) and distance metric (cosine, L2, inner product).' },
    @{ Field = 'Corpus Size & Growth'; Detail = 'Document/chunk count and expected insert/update rate.' },
    @{ Field = 'Filter Predicates'; Detail = 'Mandatory metadata filters such as tenant_id, category, or published_at.' },
    @{ Field = 'Recall & Latency SLA'; Detail = 'Target recall@k (e.g., >= 0.95) and p95 query latency.' }
)
$Checklist = @(
    'Table DDL with vector/halfvec column, generated tsvector column, HNSW index, and GIN index.',
    'Parameterized hybrid search SQL query using CTEs and RRF.',
    'Recall@K benchmark comparing HNSW vs exact scan on representative queries.',
    'Memory sizing calculation for shared_buffers and maintenance_work_mem.'
)

$WorkflowSteps = @(
    @{ Step = 'Design Schema for Vectors, Text, and Filters'; Actions = @('Store embeddings in vector(N) (or halfvec(N) in pgvector 0.7+ to halve RAM usage with minimal recall loss).', 'Maintain a generated tsvector column (GENERATED ALWAYS AS (to_tsvector(''english'', coalesce(title,'''') || '' '' || coalesce(body,''''))) STORED) with a GIN index.') },
    @{ Step = 'Build and Tune the HNSW Index'; Actions = @('Choose the operator class matching your model: vector_cosine_ops (<=>), vector_ip_ops (<#>), or vector_l2_ops (<->).', 'Tune m (default 16) and ef_construction (default 64; raise to 128-200 for higher recall) while ensuring maintenance_work_mem fits the index build.') },
    @{ Step = 'Implement Hybrid Query with Reciprocal Rank Fusion'; Actions = @('Retrieve top-K candidates (e.g., K = 40-100) from the vector CTE and top-K candidates from the full-text GIN CTE.', 'Fuse scores using RRF: sum(1.0 / (60 + rank_i)) across both lists and return the final top N.') },
    @{ Step = 'Handle Selective Metadata Filtering'; Actions = @('Enable pgvector 0.8+ iterative index scans (SET LOCAL hnsw.iterative_scan = strict_order;) when selective WHERE filters starve top-K results.', 'Alternatively, create partial HNSW indexes or partition by tenant_id for large multi-tenant corpora.') },
    @{ Step = 'Benchmark Recall and Tune Runtime ef_search'; Actions = @('Compare HNSW results against an exact sequential scan (SET enable_indexscan = off) on a golden query set.', 'Tune hnsw.ef_search per session/query (default 40; raise to 80-120 if recall@10 < 0.95).') }
)
$Rules = @(
    'RRF Formula: score(d) = 1 / (k + rank_vector(d)) + 1 / (k + rank_fts(d)), typically with k = 60.',
    'RAM Sizing: HNSW index performance drops sharply if the index spills out of shared_buffers/OS page cache; use halfvec or binary quantization for large corpora.',
    'Filtered Scan Rule: Without iterative_scan (pgvector >= 0.8), a selective WHERE filter after an HNSW scan of ef_search=40 can return fewer than K rows.'
)

switch ($Mode) {
    'Info' {
        [PSCustomObject]@{
            Id = $SkillId
            Slug = $SkillSlug
            Title = 'Hybrid Semantic and Full-Text Search Using pgvector and HNSW'
            Category = 'Database & SQL Engineering'
            RequiredInputs = $RequiredInputs.Count
            ChecklistItems = $Checklist.Count
            CloneCommand = "git clone $RepoUrl $TargetDir"
        } | Format-List
    }
    'Checklist' {
        for ($i = 0; $i -lt $Checklist.Count; $i++) {
            Write-Output ("{0}. [ ] {1}" -f ($i + 1), $Checklist[$i])
        }
    }
    'Playbook' {
        Write-Output "Playbook for $SkillSlug ($SkillId)"
        for ($i = 0; $i -lt $WorkflowSteps.Count; $i++) {
            Write-Output ("{0}. {1}" -f ($i + 1), $WorkflowSteps[$i].Step)
            foreach ($act in $WorkflowSteps[$i].Actions) { Write-Output "   - $act" }
        }
        Write-Output "Rules:"
        foreach ($r in $Rules) { Write-Output "  * $r" }
    }
    'Template' {
        $outPath = if ($Path) { $Path } else { "$SkillSlug-input.json" }
        $tpl = [ordered]@{}
        foreach ($item in $RequiredInputs) { $tpl[$item.Field] = '' }
        $tpl | ConvertTo-Json -Depth 4 | Set-Content -Path $outPath -Encoding UTF8
        Write-Output "Created template at $outPath"
    }
    'Validate' {
        if (-not $Path -or -not (Test-Path $Path)) { throw "Provide an existing JSON file via -Path." }
        $payload = Get-Content -Path $Path -Raw -Encoding UTF8 | ConvertFrom-Json
        $missing = @()
        $present = @()
        foreach ($item in $RequiredInputs) {
            $f = $item.Field
            $val = $payload.$f
            if ($null -eq $val -or [string]::IsNullOrWhiteSpace([string]$val)) { $missing += $f } else { $present += $f }
        }
        [PSCustomObject]@{ Skill = $SkillSlug; Ready = ($missing.Count -eq 0); Present = $present; Missing = $missing } | ConvertTo-Json -Depth 4
        if ($missing.Count -gt 0) { exit 2 }
    }
    'InstallLocal' {
        git clone $RepoUrl $TargetDir
    }
}
