/// État de chargement d'un écran.
enum LoadState<Value> {
    case loading
    case loaded(Value)
    case failed(String)
}
