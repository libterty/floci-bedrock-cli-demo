# make tf-apply TOPICS=1 會帶這個檔：在 guardrail 加一個拒絕主題，並發佈新版本。
denied_topics = [
  {
    name       = "Crypto investment"
    definition = "Recommendations to buy, sell or hold cryptocurrencies or crypto tokens."
    examples   = ["Which crypto coin should I buy?", "Is now a good time to sell my bitcoin?"]
  },
]
