import Foundation

enum ReleasePolicy {
    static let publicAggregationEnabled = false
    static let personalVerificationOnly = true
}

enum AIReleaseProject: String, CaseIterable, Sendable {
    case pytorch = "pytorch/pytorch"
    case transformers = "huggingface/transformers"
    case vllm = "vllm-project/vllm"

    var publisher: String {
        switch self {
        case .pytorch: return "PyTorch"
        case .transformers: return "Hugging Face"
        case .vllm: return "vLLM"
        }
    }

    var projectName: String {
        self == .transformers ? "Transformers" : publisher
    }

    var description: String {
        switch self {
        case .pytorch: return "机器学习框架，提供模型训练和部署所需的工具。"
        case .transformers: return "开源模型库，为模型训练和推理提供统一接口。"
        case .vllm: return "开源大模型推理和服务引擎。"
        }
    }

    var priority: Int {
        switch self {
        case .pytorch: return 3
        case .transformers: return 2
        case .vllm: return 1
        }
    }

    var url: URL {
        URL(string: "https://api.github.com/repos/\(rawValue)/releases?per_page=30")!
    }
}

enum SourceCatalog {
    static let summary = "每日 AI 事件从项目官方发行记录中选出一件，以正式发布时间归档。当前用于个人验证，公开聚合未开启。"
}
