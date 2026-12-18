import fs from "node:fs";
import path from "node:path";

export interface SkillInputSpec {
  field: string;
  detail: string;
}

export interface WorkflowStepSpec {
  stepTitle: string;
  actions: string[];
}

export interface SkillSpecification {
  id: string;
  slug: string;
  title: string;
  description: string;
  category: string;
  language: string;
  inputsRequired: SkillInputSpec[];
  workflowSteps: WorkflowStepSpec[];
  rules: string[];
  pitfalls: string[];
  checklist: string[];
}

export interface ValidationSummary {
  slug: string;
  ready: boolean;
  readinessPercent: number;
  presentFields: string[];
  missingFields: string[];
}

export const SKILL_SPEC: SkillSpecification = {
  "id": "060",
  "slug": "sql-vector-pgvector-hybrid-search",
  "title": "Hybrid Semantic and Full-Text Search Using pgvector and HNSW",
  "description": "Builds low-latency semantic and hybrid keyword-plus-vector search in PostgreSQL using pgvector HNSW indexes, tsvector BM25/ts_rank, and Reciprocal Rank Fusion.",
  "category": "Database & SQL Engineering",
  "language": "en",
  "nd30Compliant": false,
  "inputsRequired": [
    {
      "field": "Embedding Model & Dimensions",
      "detail": "Vector dimensions (e.g., 384, 768, 1536) and distance metric (cosine, L2, inner product)."
    },
    {
      "field": "Corpus Size & Growth",
      "detail": "Document/chunk count and expected insert/update rate."
    },
    {
      "field": "Filter Predicates",
      "detail": "Mandatory metadata filters such as tenant_id, category, or published_at."
    },
    {
      "field": "Recall & Latency SLA",
      "detail": "Target recall@k (e.g., >= 0.95) and p95 query latency."
    }
  ],
  "workflowSteps": [
    {
      "stepTitle": "Design Schema for Vectors, Text, and Filters",
      "actions": [
        "Store embeddings in vector(N) (or halfvec(N) in pgvector 0.7+ to halve RAM usage with minimal recall loss).",
        "Maintain a generated tsvector column (GENERATED ALWAYS AS (to_tsvector('english', coalesce(title,'') || ' ' || coalesce(body,''))) STORED) with a GIN index."
      ]
    },
    {
      "stepTitle": "Build and Tune the HNSW Index",
      "actions": [
        "Choose the operator class matching your model: vector_cosine_ops (<=>), vector_ip_ops (<#>), or vector_l2_ops (<->).",
        "Tune m (default 16) and ef_construction (default 64; raise to 128-200 for higher recall) while ensuring maintenance_work_mem fits the index build."
      ]
    },
    {
      "stepTitle": "Implement Hybrid Query with Reciprocal Rank Fusion",
      "actions": [
        "Retrieve top-K candidates (e.g., K = 40-100) from the vector CTE and top-K candidates from the full-text GIN CTE.",
        "Fuse scores using RRF: sum(1.0 / (60 + rank_i)) across both lists and return the final top N."
      ]
    },
    {
      "stepTitle": "Handle Selective Metadata Filtering",
      "actions": [
        "Enable pgvector 0.8+ iterative index scans (SET LOCAL hnsw.iterative_scan = strict_order;) when selective WHERE filters starve top-K results.",
        "Alternatively, create partial HNSW indexes or partition by tenant_id for large multi-tenant corpora."
      ]
    },
    {
      "stepTitle": "Benchmark Recall and Tune Runtime ef_search",
      "actions": [
        "Compare HNSW results against an exact sequential scan (SET enable_indexscan = off) on a golden query set.",
        "Tune hnsw.ef_search per session/query (default 40; raise to 80-120 if recall@10 < 0.95)."
      ]
    }
  ],
  "rules": [
    "RRF Formula: score(d) = 1 / (k + rank_vector(d)) + 1 / (k + rank_fts(d)), typically with k = 60.",
    "RAM Sizing: HNSW index performance drops sharply if the index spills out of shared_buffers/OS page cache; use halfvec or binary quantization for large corpora.",
    "Filtered Scan Rule: Without iterative_scan (pgvector >= 0.8), a selective WHERE filter after an HNSW scan of ef_search=40 can return fewer than K rows."
  ],
  "pitfalls": [
    "Using mismatched distance operators (e.g., indexing with vector_l2_ops while querying with <=> cosine distance), causing PostgreSQL to skip the HNSW index.",
    "Querying without a LIMIT on the vector ORDER BY clause, forcing a sequential scan.",
    "Storing 1536-dim float32 vectors for 5M rows without checking RAM (~30 GB raw vectors + HNSW graph overhead), causing severe disk thrashing."
  ],
  "checklist": [
    "Table DDL with vector/halfvec column, generated tsvector column, HNSW index, and GIN index.",
    "Parameterized hybrid search SQL query using CTEs and RRF.",
    "Recall@K benchmark comparing HNSW vs exact scan on representative queries.",
    "Memory sizing calculation for shared_buffers and maintenance_work_mem."
  ]
};

export function createInputTemplate(): Record<string, string> {
  const template: Record<string, string> = {};
  for (const item of SKILL_SPEC.inputsRequired) {
    template[item.field] = "";
  }
  return template;
}

export function validateSkillInput(payload: Record<string, unknown>): ValidationSummary {
  const presentFields: string[] = [];
  const missingFields: string[] = [];
  for (const item of SKILL_SPEC.inputsRequired) {
    const raw = payload[item.field];
    const hasValue = raw !== undefined && raw !== null && String(raw).trim().length > 0;
    if (hasValue) presentFields.push(item.field);
    else missingFields.push(item.field);
  }
  const total = SKILL_SPEC.inputsRequired.length;
  const readinessPercent = total > 0 ? Math.round((presentFields.length / total) * 1000) / 10 : 100;
  return { slug: SKILL_SPEC.slug, ready: missingFields.length === 0, readinessPercent, presentFields, missingFields };
}

function runCli(): void {
  const args = process.argv.slice(2);
  if (args.includes("--checklist")) {
    console.log(SKILL_SPEC.checklist.map((item, idx) => `${idx + 1}. [ ] ${item}`).join("\n"));
    return;
  }
  const tplIdx = args.indexOf("--template");
  if (tplIdx !== -1 && args[tplIdx + 1]) {
    const outPath = path.resolve(args[tplIdx + 1]);
    fs.writeFileSync(outPath, JSON.stringify(createInputTemplate(), null, 2) + "\n", "utf8");
    console.log("Wrote template:", outPath);
    return;
  }
  const valIdx = args.indexOf("--validate");
  if (valIdx !== -1 && args[valIdx + 1]) {
    const parsed = JSON.parse(fs.readFileSync(path.resolve(args[valIdx + 1]), "utf8")) as Record<string, unknown>;
    const result = validateSkillInput(parsed);
    console.log(JSON.stringify(result, null, 2));
    if (!result.ready) process.exitCode = 2;
    return;
  }
  console.log(JSON.stringify({
    id: SKILL_SPEC.id,
    slug: SKILL_SPEC.slug,
    title: SKILL_SPEC.title,
    category: SKILL_SPEC.category,
    inputs: SKILL_SPEC.inputsRequired.map((x) => x.field),
  }, null, 2));
}

if (process.argv[1] && process.argv[1].endsWith("skill_runner.ts")) {
  runCli();
}
