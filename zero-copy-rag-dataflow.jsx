import React from 'react';

const ZeroCopyRAGDiagram = () => {
  return (
    <div className="w-full h-screen bg-gradient-to-br from-slate-50 to-slate-100 p-8 overflow-auto">
      <svg
        viewBox="0 0 1600 1400"
        className="w-full max-w-7xl mx-auto bg-white rounded-lg shadow-2xl"
        style={{ minHeight: '1400px' }}
      >
        {/* Define gradients and patterns */}
        <defs>
          <linearGradient id="azureGradient" x1="0%" y1="0%" x2="100%" y2="100%">
            <stop offset="0%" style={{ stopColor: '#0078D4', stopOpacity: 0.9 }} />
            <stop offset="100%" style={{ stopColor: '#0063B1', stopOpacity: 0.95 }} />
          </linearGradient>
          <linearGradient id="netappGradient" x1="0%" y1="0%" x2="100%" y2="100%">
            <stop offset="0%" style={{ stopColor: '#0067C5', stopOpacity: 0.9 }} />
            <stop offset="100%" style={{ stopColor: '#003BA0', stopOpacity: 0.95 }} />
          </linearGradient>
          <linearGradient id="fabricGradient" x1="0%" y1="0%" x2="100%" y2="100%">
            <stop offset="0%" style={{ stopColor: '#F25022', stopOpacity: 0.9 }} />
            <stop offset="100%" style={{ stopColor: '#D63D1F', stopOpacity: 0.95 }} />
          </linearGradient>
          <linearGradient id="foundryGradient" x1="0%" y1="0%" x2="100%" y2="100%">
            <stop offset="0%" style={{ stopColor: '#7B1FA2', stopOpacity: 0.9 }} />
            <stop offset="100%" style={{ stopColor: '#5A1279', stopOpacity: 0.95 }} />
          </linearGradient>
          <linearGradient id="searchGradient" x1="0%" y1="0%" x2="100%" y2="100%">
            <stop offset="0%" style={{ stopColor: '#FF8C00', stopOpacity: 0.9 }} />
            <stop offset="100%" style={{ stopColor: '#E67E00', stopOpacity: 0.95 }} />
          </linearGradient>
          <marker
            id="arrowhead"
            markerWidth="10"
            markerHeight="10"
            refX="9"
            refY="3"
            orient="auto"
          >
            <polygon points="0 0, 10 3, 0 6" fill="#4B5563" />
          </marker>
          <marker
            id="arrowhead-dotted"
            markerWidth="10"
            markerHeight="10"
            refX="9"
            refY="3"
            orient="auto"
          >
            <polygon points="0 0, 10 3, 0 6" fill="#10B981" />
          </marker>
          <pattern id="dotted" patternUnits="userSpaceOnUse" width="8" height="8">
            <circle cx="4" cy="4" r="1.5" fill="none" />
          </pattern>
        </defs>

        {/* Title */}
        <text
          x="800"
          y="35"
          fontSize="28"
          fontWeight="700"
          textAnchor="middle"
          fill="#1F2937"
        >
          Zero-Copy RAG Pipeline Architecture
        </text>

        {/* ===== LAYER 1: DATA SOURCE ===== */}
        {/* SUSE Linux VM */}
        <rect
          x="50"
          y="100"
          width="200"
          height="120"
          rx="8"
          fill="#F3F4F6"
          stroke="#6B7280"
          strokeWidth="2"
        />
        <rect
          x="60"
          y="110"
          width="180"
          height="30"
          rx="4"
          fill="#E5E7EB"
          stroke="#9CA3AF"
          strokeWidth="1"
        />
        <text
          x="150"
          y="132"
          fontSize="13"
          fontWeight="700"
          textAnchor="middle"
          fill="#111827"
        >
          SUSE Linux VM
        </text>
        <circle cx="90" cy="165" r="4" fill="#6B7280" />
        <text
          x="110"
          y="160"
          fontSize="11"
          fill="#374151"
        >
          NFSv4.1 Mount
        </text>
        <circle cx="90" cy="190" r="4" fill="#6B7280" />
        <text
          x="110"
          y="185"
          fontSize="11"
          fill="#374151"
        >
          PDFs, CSVs, Reports
        </text>

        {/* ANF Volume */}
        <rect
          x="350"
          y="100"
          width="220"
          height="120"
          rx="8"
          fill="url(#netappGradient)"
          stroke="#003BA0"
          strokeWidth="2"
        />
        <text
          x="460"
          y="135"
          fontSize="13"
          fontWeight="700"
          textAnchor="middle"
          fill="white"
        >
          Azure NetApp Files
        </text>
        <text
          x="460"
          y="155"
          fontSize="11"
          textAnchor="middle"
          fill="rgba(255,255,255,0.9)"
        >
          Volume
        </text>
        <circle cx="390" cy="180" r="4" fill="rgba(255,255,255,0.8)" />
        <text
          x="410"
          y="175"
          fontSize="10"
          fill="rgba(255,255,255,0.9)"
        >
          Flexible SL
        </text>
        <circle cx="390" cy="205" r="4" fill="rgba(255,255,255,0.8)" />
        <text
          x="410"
          y="200"
          fontSize="10"
          fill="rgba(255,255,255,0.9)"
        >
          Standard Networking
        </text>

        {/* Arrow: VM to ANF */}
        <line
          x1="250"
          y1="160"
          x2="350"
          y2="160"
          stroke="#4B5563"
          strokeWidth="2.5"
          markerEnd="url(#arrowhead)"
        />
        <text
          x="298"
          y="150"
          fontSize="10"
          fontWeight="600"
          fill="#1F2937"
          textAnchor="middle"
        >
          NFSv4.1 Mount
        </text>

        {/* ===== LAYER 2: OBJECT ACCESS ===== */}
        {/* ANF Object REST API Bucket */}
        <rect
          x="700"
          y="100"
          width="240"
          height="120"
          rx="8"
          fill="url(#netappGradient)"
          stroke="#003BA0"
          strokeWidth="2"
        />
        <text
          x="820"
          y="135"
          fontSize="13"
          fontWeight="700"
          textAnchor="middle"
          fill="white"
        >
          ANF Object REST API
        </text>
        <text
          x="820"
          y="155"
          fontSize="11"
          textAnchor="middle"
          fill="rgba(255,255,255,0.9)"
        >
          Bucket (S3-Compatible)
        </text>
        <circle cx="740" cy="180" r="4" fill="rgba(255,255,255,0.8)" />
        <text
          x="760"
          y="175"
          fontSize="9"
          fill="rgba(255,255,255,0.9)"
        >
          Self-signed TLS
        </text>
        <circle cx="740" cy="200" r="4" fill="rgba(255,255,255,0.8)" />
        <text
          x="760"
          y="195"
          fontSize="9"
          fill="rgba(255,255,255,0.9)"
        >
          Access + Secret Keys
        </text>

        {/* Arrow: ANF to REST API */}
        <line
          x1="570"
          y1="160"
          x2="700"
          y2="160"
          stroke="#4B5563"
          strokeWidth="2.5"
          markerEnd="url(#arrowhead)"
        />
        <text
          x="635"
          y="150"
          fontSize="10"
          fontWeight="600"
          fill="#1F2937"
          textAnchor="middle"
        >
          NFS Data
        </text>

        {/* ===== LAYER 3: ON-PREM BRIDGE ===== */}
        {/* On-Premises Data Gateway */}
        <rect
          x="1080"
          y="100"
          width="240"
          height="120"
          rx="8"
          fill="#E0E7FF"
          stroke="#4338CA"
          strokeWidth="2"
        />
        <rect
          x="1090"
          y="110"
          width="220"
          height="30"
          rx="4"
          fill="#C7D2FE"
          stroke="#818CF8"
          strokeWidth="1"
        />
        <text
          x="1200"
          y="132"
          fontSize="13"
          fontWeight="700"
          textAnchor="middle"
          fill="#1F2937"
        >
          On-Premises Data
        </text>
        <text
          x="1200"
          y="152"
          fontSize="13"
          fontWeight="700"
          textAnchor="middle"
          fill="#1F2937"
        >
          Gateway (Windows VM)
        </text>
        <circle cx="1120" cy="185" r="4" fill="#4338CA" />
        <text
          x="1140"
          y="180"
          fontSize="9"
          fill="#374151"
        >
          Self-signed Cert
        </text>
        <circle cx="1120" cy="205" r="4" fill="#4338CA" />
        <text
          x="1140"
          y="200"
          fontSize="9"
          fill="#374151"
        >
          Hosts file mapping
        </text>

        {/* Arrow: REST API to OPDG */}
        <line
          x1="940"
          y1="160"
          x2="1080"
          y2="160"
          stroke="#4B5563"
          strokeWidth="2.5"
          markerEnd="url(#arrowhead)"
        />
        <text
          x="1008"
          y="150"
          fontSize="10"
          fontWeight="600"
          fill="#1F2937"
          textAnchor="middle"
        >
          Private VNet Bridge
        </text>

        {/* ===== LAYER 4: FABRIC & SEARCH ===== */}
        {/* Microsoft Fabric OneLake */}
        <rect
          x="50"
          y="350"
          width="260"
          height="160"
          rx="8"
          fill="url(#fabricGradient)"
          stroke="#D63D1F"
          strokeWidth="2"
        />
        <text
          x="180"
          y="385"
          fontSize="13"
          fontWeight="700"
          textAnchor="middle"
          fill="white"
        >
          Microsoft Fabric
        </text>
        <text
          x="180"
          y="405"
          fontSize="13"
          fontWeight="700"
          textAnchor="middle"
          fill="white"
        >
          OneLake
        </text>
        <circle cx="90" cy="435" r="4" fill="rgba(255,255,255,0.8)" />
        <text
          x="110"
          y="430"
          fontSize="10"
          fill="rgba(255,255,255,0.9)"
        >
          Workspace
        </text>
        <circle cx="90" cy="460" r="4" fill="rgba(255,255,255,0.8)" />
        <text
          x="110"
          y="455"
          fontSize="10"
          fill="rgba(255,255,255,0.9)"
        >
          Lakehouse
        </text>
        <circle cx="90" cy="485" r="4" fill="rgba(255,255,255,0.8)" />
        <text
          x="110"
          y="480"
          fontSize="10"
          fill="rgba(255,255,255,0.9)"
        >
          OneLake Shortcut
        </text>

        {/* Shortcut connection arrow (dotted - zero copy) */}
        <line
          x1="310"
          y1="430"
          x2="1080"
          y2="160"
          stroke="#10B981"
          strokeWidth="2.5"
          strokeDasharray="8,4"
          markerEnd="url(#arrowhead-dotted)"
        />
        <rect
          x="650"
          y="285"
          width="160"
          height="35"
          rx="4"
          fill="#D1FAE5"
          stroke="#059669"
          strokeWidth="1.5"
        />
        <text
          x="730"
          y="308"
          fontSize="10"
          fontWeight="600"
          textAnchor="middle"
          fill="#065F46"
        >
          Zero-Copy Shortcut
        </text>

        {/* Azure AI Search Service */}
        <rect
          x="400"
          y="350"
          width="240"
          height="160"
          rx="8"
          fill="url(#searchGradient)"
          stroke="#E67E00"
          strokeWidth="2"
        />
        <text
          x="520"
          y="385"
          fontSize="13"
          fontWeight="700"
          textAnchor="middle"
          fill="white"
        >
          Azure AI Search
        </text>
        <text
          x="520"
          y="405"
          fontSize="11"
          textAnchor="middle"
          fill="rgba(255,255,255,0.9)"
        >
          Service
        </text>
        <circle cx="440" cy="435" r="4" fill="rgba(255,255,255,0.8)" />
        <text
          x="460"
          y="430"
          fontSize="9"
          fill="rgba(255,255,255,0.9)"
        >
          Document Intelligence
        </text>
        <circle cx="440" cy="460" r="4" fill="rgba(255,255,255,0.8)" />
        <text
          x="460"
          y="455"
          fontSize="9"
          fill="rgba(255,255,255,0.9)"
        >
          Text Splitting (2K/500)
        </text>
        <circle cx="440" cy="485" r="4" fill="rgba(255,255,255,0.8)" />
        <text
          x="460"
          y="480"
          fontSize="9"
          fill="rgba(255,255,255,0.9)"
        >
          text-embedding-3-lg
        </text>

        {/* Arrow: Fabric to AI Search */}
        <line
          x1="310"
          y1="430"
          x2="400"
          y2="430"
          stroke="#4B5563"
          strokeWidth="2.5"
          markerEnd="url(#arrowhead)"
        />
        <text
          x="355"
          y="420"
          fontSize="10"
          fontWeight="600"
          fill="#1F2937"
          textAnchor="middle"
        >
          Data Source
        </text>

        {/* AI Search continued (Vector Index) */}
        <rect
          x="700"
          y="350"
          width="240"
          height="160"
          rx="8"
          fill="url(#searchGradient)"
          stroke="#E67E00"
          strokeWidth="2"
        />
        <text
          x="820"
          y="385"
          fontSize="13"
          fontWeight="700"
          textAnchor="middle"
          fill="white"
        >
          AI Search
        </text>
        <text
          x="820"
          y="405"
          fontSize="13"
          fontWeight="700"
          textAnchor="middle"
          fill="white"
        >
          Vector Index
        </text>
        <circle cx="740" cy="435" r="4" fill="rgba(255,255,255,0.8)" />
        <text
          x="760"
          y="430"
          fontSize="9"
          fill="rgba(255,255,255,0.9)"
        >
          HNSW Indexing
        </text>
        <circle cx="740" cy="460" r="4" fill="rgba(255,255,255,0.8)" />
        <text
          x="760"
          y="455"
          fontSize="9"
          fill="rgba(255,255,255,0.9)"
        >
          Hybrid Retrieval
        </text>
        <circle cx="740" cy="485" r="4" fill="rgba(255,255,255,0.8)" />
        <text
          x="760"
          y="480"
          fontSize="9"
          fill="rgba(255,255,255,0.9)"
        >
          Semantic Reranker
        </text>

        {/* Arrow: AI Search to Vector Index */}
        <line
          x1="640"
          y1="430"
          x2="700"
          y2="430"
          stroke="#4B5563"
          strokeWidth="2.5"
          markerEnd="url(#arrowhead)"
        />
        <text
          x="670"
          y="420"
          fontSize="10"
          fontWeight="600"
          fill="#1F2937"
          textAnchor="middle"
        >
          Pipeline
        </text>

        {/* ===== LAYER 5: FOUNDRY AGENT ===== */}
        {/* Microsoft Foundry AI Agent */}
        <rect
          x="1050"
          y="350"
          width="280"
          height="160"
          rx="8"
          fill="url(#foundryGradient)"
          stroke="#5A1279"
          strokeWidth="2"
        />
        <text
          x="1190"
          y="385"
          fontSize="13"
          fontWeight="700"
          textAnchor="middle"
          fill="white"
        >
          Microsoft Foundry
        </text>
        <text
          x="1190"
          y="405"
          fontSize="13"
          fontWeight="700"
          textAnchor="middle"
          fill="white"
        >
          AI Agent
        </text>
        <circle cx="1090" cy="435" r="4" fill="rgba(255,255,255,0.8)" />
        <text
          x="1110"
          y="430"
          fontSize="9"
          fill="rgba(255,255,255,0.9)"
        >
          GPT-4.1 Reasoning
        </text>
        <circle cx="1090" cy="460" r="4" fill="rgba(255,255,255,0.8)" />
        <text
          x="1110"
          y="455"
          fontSize="9"
          fill="rgba(255,255,255,0.9)"
        >
          Function Calls
        </text>
        <circle cx="1090" cy="485" r="4" fill="rgba(255,255,255,0.8)" />
        <text
          x="1110"
          y="480"
          fontSize="9"
          fill="rgba(255,255,255,0.9)"
        >
          Safeguards & Guardrails
        </text>

        {/* Arrow: Vector Index to Foundry */}
        <line
          x1="940"
          y1="430"
          x2="1050"
          y2="430"
          stroke="#4B5563"
          strokeWidth="2.5"
          markerEnd="url(#arrowhead)"
        />
        <text
          x="995"
          y="420"
          fontSize="10"
          fontWeight="600"
          fill="#1F2937"
          textAnchor="middle"
        >
          RAG Grounding
        </text>

        {/* ===== SUPPORTING SERVICES ===== */}
        {/* Agent Memory (Cosmos DB) */}
        <rect
          x="1050"
          y="600"
          width="130"
          height="90"
          rx="8"
          fill="url(#azureGradient)"
          stroke="#0063B1"
          strokeWidth="2"
        />
        <text
          x="1115"
          y="630"
          fontSize="12"
          fontWeight="700"
          textAnchor="middle"
          fill="white"
        >
          Cosmos DB
        </text>
        <text
          x="1115"
          y="650"
          fontSize="10"
          textAnchor="middle"
          fill="rgba(255,255,255,0.9)"
        >
          Agent Memory
        </text>

        {/* Arrow: Foundry to Cosmos */}
        <line
          x1="1190"
          y1="510"
          x2="1115"
          y2="600"
          stroke="#4B5563"
          strokeWidth="2"
          markerEnd="url(#arrowhead)"
        />

        {/* Code Interpreter / File Generation */}
        <rect
          x="1220"
          y="600"
          width="130"
          height="90"
          rx="8"
          fill="url(#azureGradient)"
          stroke="#0063B1"
          strokeWidth="2"
        />
        <text
          x="1285"
          y="630"
          fontSize="12"
          fontWeight="700"
          textAnchor="middle"
          fill="white"
        >
          Code
        </text>
        <text
          x="1285"
          y="648"
          fontSize="12"
          fontWeight="700"
          textAnchor="middle"
          fill="white"
        >
          Interpreter
        </text>

        {/* Arrow: Foundry to Code Interpreter */}
        <line
          x1="1250"
          y1="510"
          x2="1285"
          y2="600"
          stroke="#4B5563"
          strokeWidth="2"
          markerEnd="url(#arrowhead)"
        />

        {/* Fabric Data Agents */}
        <rect
          x="50"
          y="600"
          width="130"
          height="90"
          rx="8"
          fill="url(#fabricGradient)"
          stroke="#D63D1F"
          strokeWidth="2"
        />
        <text
          x="115"
          y="630"
          fontSize="12"
          fontWeight="700"
          textAnchor="middle"
          fill="white"
        >
          Fabric Data
        </text>
        <text
          x="115"
          y="648"
          fontSize="12"
          fontWeight="700"
          textAnchor="middle"
          fill="white"
        >
          Agents
        </text>

        {/* Arrow: OneLake to Data Agents */}
        <line
          x1="180"
          y1="510"
          x2="115"
          y2="600"
          stroke="#4B5563"
          strokeWidth="2"
          markerEnd="url(#arrowhead)"
        />

        {/* Image Verbalization (optional) */}
        <rect
          x="220"
          y="600"
          width="130"
          height="90"
          rx="8"
          fill="url(#searchGradient)"
          stroke="#E67E00"
          strokeWidth="2"
        />
        <text
          x="285"
          y="630"
          fontSize="12"
          fontWeight="700"
          textAnchor="middle"
          fill="white"
        >
          Image
        </text>
        <text
          x="285"
          y="648"
          fontSize="12"
          fontWeight="700"
          textAnchor="middle"
          fill="white"
        >
          Verbalization
        </text>
        <text
          x="285"
          y="668"
          fontSize="9"
          textAnchor="middle"
          fill="rgba(255,255,255,0.8)"
        >
          (Optional)
        </text>

        {/* Arrow: AI Search to Image Verbalization */}
        <line
          x1="700"
          y1="510"
          x2="285"
          y2="600"
          stroke="#4B5563"
          strokeWidth="2"
          strokeDasharray="4,4"
          markerEnd="url(#arrowhead)"
        />

        {/* ===== LEGEND ===== */}
        <g>
          {/* Legend Box */}
          <rect
            x="50"
            y="800"
            width="1280"
            height="120"
            rx="8"
            fill="#F9FAFB"
            stroke="#D1D5DB"
            strokeWidth="1"
          />
          <text
            x="60"
            y="825"
            fontSize="13"
            fontWeight="700"
            fill="#1F2937"
          >
            Legend
          </text>

          {/* Solid line */}
          <line
            x1="60"
            y1="860"
            x2="120"
            y2="860"
            stroke="#4B5563"
            strokeWidth="2.5"
            markerEnd="url(#arrowhead)"
          />
          <text
            x="135"
            y="865"
            fontSize="11"
            fill="#374151"
          >
            Data Flow / Active Transfer
          </text>

          {/* Dotted line */}
          <line
            x1="380"
            y1="860"
            x2="440"
            y2="860"
            stroke="#10B981"
            strokeWidth="2.5"
            strokeDasharray="8,4"
            markerEnd="url(#arrowhead-dotted)"
          />
          <text
            x="455"
            y="865"
            fontSize="11"
            fill="#374151"
          >
            Zero-Copy Access (No Data Movement)
          </text>

          {/* Optional dashed */}
          <line
            x1="810"
            y1="860"
            x2="870"
            y2="860"
            stroke="#4B5563"
            strokeWidth="2"
            strokeDasharray="4,4"
            markerEnd="url(#arrowhead)"
          />
          <text
            x="885"
            y="865"
            fontSize="11"
            fill="#374151"
          >
            Optional Component
          </text>

          {/* Service key */}
          <circle cx="68" cy="900" r="5" fill="#0067C5" />
          <text x="85" y="905" fontSize="11" fill="#374151">
            NetApp
          </text>

          <circle cx="210" cy="900" r="5" fill="#F25022" />
          <text x="227" y="905" fontSize="11" fill="#374151">
            Microsoft Fabric
          </text>

          <circle cx="380" cy="900" r="5" fill="#FF8C00" />
          <text x="397" y="905" fontSize="11" fill="#374151">
            AI Search
          </text>

          <circle cx="560" cy="900" r="5" fill="#7B1FA2" />
          <text x="577" y="905" fontSize="11" fill="#374151">
            Microsoft Foundry
          </text>

          <circle cx="800" cy="900" r="5" fill="#0078D4" />
          <text x="817" y="905" fontSize="11" fill="#374151">
            Azure Services
          </text>

          <circle cx="1040" cy="900" r="5" fill="#4338CA" />
          <text x="1057" y="905" fontSize="11" fill="#374151">
            On-Premises
          </text>
        </g>

        {/* ===== FOOTER ===== */}
        <text
          x="800"
          y="1050"
          fontSize="14"
          fontWeight="700"
          textAnchor="middle"
          fill="#1F2937"
        >
          Zero-Copy RAG Pipeline — Azure NetApp Files + Microsoft Fabric OneLake + Microsoft Foundry AI
        </text>

        {/* Key Characteristics */}
        <g>
          <rect
            x="50"
            y="1080"
            width="1280"
            height="280"
            rx="8"
            fill="#F0F9FF"
            stroke="#0284C7"
            strokeWidth="1"
          />
          <text
            x="70"
            y="1110"
            fontSize="12"
            fontWeight="700"
            fill="#0369A1"
          >
            Architecture Highlights
          </text>

          {/* Column 1 */}
          <circle cx="80" cy="1150" r="3" fill="#0369A1" />
          <text
            x="95"
            y="1154"
            fontSize="11"
            fill="#0C4A6E"
          >
            <tspan x="95" dy="0">
              <tspan fontWeight="600">Zero-Copy Access:</tspan> OneLake Shortcut reads ANF data on-demand via Object REST API,
            </tspan>
            <tspan x="95" dy="16">no data duplication or movement</tspan>
          </text>

          <circle cx="80" cy="1190" r="3" fill="#0369A1" />
          <text
            x="95"
            y="1194"
            fontSize="11"
            fill="#0C4A6E"
          >
            <tspan x="95" dy="0">
              <tspan fontWeight="600">Private Network Bridge:</tspan> On-Premises Data Gateway (Windows) securely connects
            </tspan>
            <tspan x="95" dy="16">on-prem ANF to Microsoft Fabric cloud via OPDG self-signed TLS certificate</tspan>
          </text>

          <circle cx="80" cy="1250" r="3" fill="#0369A1" />
          <text
            x="95"
            y="1254"
            fontSize="11"
            fill="#0C4A6E"
          >
            <tspan x="95" dy="0">
              <tspan fontWeight="600">Intelligent RAG Grounding:</tspan> AI Search processes documents with Document Intelligence
            </tspan>
            <tspan x="95" dy="16">(OCR/Layout), creates 3072-dim embeddings with text-embedding-3-large, enables hybrid retrieval</tspan>
          </text>

          <circle cx="80" cy="1310" r="3" fill="#0369A1" />
          <text
            x="95"
            y="1314"
            fontSize="11"
            fill="#0C4A6E"
          >
            <tspan x="95" dy="0">
              <tspan fontWeight="600">Agentic Intelligence:</tspan> Microsoft Foundry AI Agent uses RAG grounding + GPT-4.1 reasoning,
            </tspan>
            <tspan x="95" dy="16">function calls, code interpretation, with Cosmos DB memory and responsible AI safeguards</tspan>
          </text>
        </g>
      </svg>
    </div>
  );
};

export default ZeroCopyRAGDiagram;
