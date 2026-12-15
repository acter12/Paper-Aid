import Foundation
final class Mock:URLProtocol {
    static var code=401
    static var count=0
    override class func canInit(with request:URLRequest)->Bool {true}
    override class func canonicalRequest(for request: URLRequest) -> URLRequest {request}
    override func startLoading(){
        precondition(request.url!.host=="api.deepseek.com")
        precondition(request.value(forHTTPHeaderField:"Authorization")=="Bearer isolated-fixture")
        Self.count += 1
        let body=try! JSONSerialization.data(withJSONObject:["choices":[["message":["content":"{\"answer\":\"受控服务答案\"}"]]]])
        client?.urlProtocol(self,didReceive:HTTPURLResponse(url:request.url!,statusCode:Self.code,httpVersion:nil,headerFields:nil)!,cacheStoragePolicy:.notAllowed)
        client?.urlProtocol(self,didLoad:body)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading(){}
}
