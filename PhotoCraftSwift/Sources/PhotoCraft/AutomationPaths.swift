import Foundation
import PhotoCraftCore
import PhotoCraftImaging

enum PathAPI {
  static let commands=["path.configure","path.draw","path.edit","path.trace","path.paint"]
  static var point:[String:Any]{BrushAPI.object(["x":BrushAPI.number(-1_000_000,1_000_000),"y":BrushAPI.number(-1_000_000,1_000_000)],required:["x","y"])}
  static var path:[String:Any]{
    let knot=BrushAPI.object(["anchor":point,"incoming":point,"outgoing":point,"smooth":BrushAPI.flag],required:["anchor","incoming","outgoing","smooth"])
    let part=BrushAPI.object(["knots":ShapeAPI.array(knot,4096),"closed":BrushAPI.flag,"operation":BrushAPI.enumeration(PathOperation.allCases.map(\.rawValue))],required:["knots","closed","operation"])
    return BrushAPI.object(["components":ShapeAPI.array(part,256),"fillRule":BrushAPI.enumeration(PathFillRule.allCases.map(\.rawValue)),"inverted":BrushAPI.flag],required:["components","fillRule","inverted"])
  }
  static func schema(_ key:String)->[String:Any]{switch key {
    case "fill":return PathFillAPI.schema
    case "path":return path
    case "marquee":return BrushAPI.object(["start":point, "end":point],required:["start","end"])
    case "points":return ShapeAPI.array(point,4096,2)
    case "corners":return ShapeAPI.array(BrushAPI.number(0,4095,integer:true),4096)
    case "tolerance":return BrushAPI.number(0.5,10)
    case "closed","workPath","stroke","simulatePressure","antiAlias","extend":return BrushAPI.flag
    case "brush":return BrushAPI.brush
    case "pathID","layerID","vectorMaskLayerID":return ["type":"string","format":"uuid"]
    case "operation":return BrushAPI.enumeration(["save","delete","selection","vectorMask","vectorMaskRevealAll","vectorMaskHideAll","vectorMaskProperties"])
    case "maskProperties":return vectorMaskPropertiesSchema
    case "method":return BrushAPI.enumeration(["freeform","curvature"])
    case "tool":return BrushAPI.enumeration(["pen","freeformPen","curvaturePen","pathSelection","directSelection"])
    case "combine":return BrushAPI.enumeration(PathOperation.allCases.map(\.rawValue))
    case "selectionMode":return BrushAPI.enumeration(SelectionMode.allCases.map(\.rawValue))
    case "feather":return BrushAPI.number(0,100)
    default:return ["type":"string","minLength":1,"maxLength":255]
  }}
  static var vectorMaskPropertiesSchema: [String: Any] {
    BrushAPI.object(["enabled": BrushAPI.flag, "linked": BrushAPI.flag,
      "density": BrushAPI.number(0, 1), "feather": BrushAPI.number(0, VectorMask.featherRange.upperBound)])
  }

  static var vectorMaskStateSchema: [String: Any] {
    var properties = vectorMaskPropertiesSchema
    properties["required"] = ["enabled", "linked", "density", "feather"]
    return ["anyOf": [["type": "null"], properties]]
  }

  static var stateSchema:[String:Any]{
    let named=BrushAPI.object(["id":schema("pathID"),"name":schema("name"),"isWorkPath":BrushAPI.flag,"path":path],required:["id","name","isWorkPath","path"])
    let fields:[String:Any]=["illustratorExport":IllustratorPathExportAPI.stateSchema,"fill":PathFillAPI.stateSchema,"paths":ShapeAPI.array(named,256),"selectedID":["anyOf":[["type":"null"],schema("pathID")]],"target":BrushAPI.enumeration(["none","saved","vectorMask","shape"]),"selectedPath":["anyOf":[["type":"null"],path]],"tolerance":schema("tolerance"),"operation":schema("combine"),"gestureActive":BrushAPI.flag,"editable":BrushAPI.flag,"tool":["type":"string"]]
    var result = fields
    result["transformSelection"] = PathTransformAPI.selectionSchema
    result["canTransform"] = BrushAPI.flag
    result["marqueePreview"] = ["anyOf": [["type": "null"], PathTransformAPI.selectionSchema]]
    result["selectedTargets"] = PathGroupsAPI.choicesStateSchema
    result["marqueeTargets"] = PathGroupsAPI.choicesStateSchema
    return BrushAPI.object(result,required:Array(result.keys))
  }
  static var capabilities:[String:Any]{["marquee":["command":"path.configure","schema":schema("marquee"),"mode":"Replace by default. Set extend to add anchors without deselecting enclosed anchors.","state":"paths.transformSelection is the committed anchor list. paths.marqueePreview reports the native drag preview.","coordinates":"Document pixels, inclusive edges, either drag direction. No pixel selection, path geometry or history change."],"vectorMaskProperties":["operation":"path.edit with vectorMaskProperties, layerID and a nonempty maskProperties object.","schema":vectorMaskPropertiesSchema,"state":"layers[].vectorMask","geometry":"Settings edits retain the current vector path and share native undo."],"vectorFilling":["gradientAlignment":"A vector mask with a filled exterior does not crop an aligned gradient to its contour bounds. Finite custom shapes and text-inside layouts reject unbounded filled regions before publication; ordinary text-on-path follows its contour.","leadingSubtract":"The first Subtract component starts with its filled exterior; later Combine, Subtract, Intersect and Exclude are resolved before antialiasing. Final path inversion remains independent. Original component order and cubic handles are retained. A live shape exterior follows the current document canvas during render and export. Move changes the contour placement. Canvas Size applies its anchor to the contour.","PSD":"PSD contours use Even-Odd filling. Import selects the native Even-Odd rule where it changes the region; equivalent rules retain their native representation. Even-Odd paths export through PSD/PSB. Nonzero paths whose region would change reject editable PSD transport instead of silently changing it.","finiteOutlines":"An unbounded exterior cannot become a finite custom-shape outline; use vector masks or selection coverage. Native92/Actions60 encoding and existing operation identities remain unchanged. Older builds have different leading-subtract rendering semantics.","qualification":"Owned Photoshop2026 RGB8 rectangle and joined-contour reference; all original AA/feather/wider path/component/platform/performance requirements remain open."],"fill":PathFillAPI.capabilities,"commands":commands,"pathSchema":path,"stateSchema":stateSchema,"resultSchema":["type":"object","required":["revision","paths"],"properties":["revision":["type":"string"],"paths":stateSchema]],"coordinates":"Document pixels, y downward. Full cubic handles retained. draw writes one path transaction; freeform fits sampled points, curvature interpolates anchors. path.configure layerID selects a shape path for native direct selection; shape.edit operation path replaces its document-space path through shared native history. pathID edits an existing saved path; omitted pathID creates/replaces Work Path when workPath=true. paint uses the selected path unless pathID is provided and paints layerID or the active raster layer.","limits":"4096 knots,256 components,100000 native input samples; API draw4096 samples. Trace/paint16MP. Existing API sharing/body limits also apply.","defaults":["tolerance":2,"method":"freeform","closed":false,"workPath":true,"stroke":false,"simulatePressure":false],"qualification":"Native geometry and brush rendering. Exact Adobe curvature/fitting/brush kernels, magnetic pen, cross-layer path editing, clipping-path export, full Fill Path history/contents/capacity/defaults and live interaction remain open. No dedicated path route in the pinned Adobe v2 contract; unsupported action descriptors remain explicit errors."]}
}
extension AutomationCommand {
  func pathFlag(_ key:String,_ fallback:Bool)throws->Bool{guard let value=parameters[key] else{return fallback};guard case .bool(let flag)=value else{throw AutomationFailure(status:400,message:"\(key) must be boolean.")};return flag}
  func pathFields(_ required:Set<String>=[],_ optional:Set<String>)throws{let keys=Set(parameters.keys);guard required.isSubset(of:keys),keys.isSubset(of:required.union(optional)) else{throw AutomationFailure(status:400,message:"Missing or irrelevant path parameters.")}}
  func pathCommand(_ document:CraftDocument,selected:VectorPath?,brush:Brush,selectedIsVectorMask:Bool=false,fillContext:PathFillContext?=nil,parsedFillOptions:PathFillOptions?=nil)throws->Command {
    let tolerance=try parameters["tolerance"].map{_ in try number("tolerance",range:0.5...10)} ?? 2
    if name=="path.trace"{try pathFields([], ["tolerance"]);return try PathTracing.command(document,tolerance:tolerance)}
    func resolved()throws->VectorPath {
      if parameters["pathID"] != nil{let id=try actionUUID("pathID");guard let saved=document.paths?.first(where:{$0.id==id}) else{throw AutomationFailure(status:404,message:"Path not found.")};return saved.path}
      guard let selected else{throw AutomationFailure(status:400,message:"Choose a path or supply pathID.")};return selected
    }
    if name=="path.paint" {
      try pathFields([], ["pathID","layerID","brush","stroke","simulatePressure","fill"])
      guard let id=try parameters["layerID"].map({_ in try actionUUID("layerID")}) ?? document.activeLayerID else{throw AutomationFailure(status:400,message:"Choose a raster layer.")}
      if let fill=parameters["fill"] {
        guard parameters["brush"]==nil,parameters["stroke"]==nil,parameters["simulatePressure"]==nil,let context=fillContext else{throw AutomationFailure(status:400,message:"Explicit fill requires captured context and cannot mix brush/stroke parameters.")}
        return try PathFill.command(resolved(),document:document,layerID:id,options:try parsedFillOptions ?? PathFillAPI.parse(fill,context:context),context:context)
      }
      let stroke=try pathFlag("stroke",false),pressure=try pathFlag("simulatePressure",false)
      guard stroke || !pressure else{throw AutomationFailure(status:400,message:"Simulate Pressure requires Stroke Path.")}
      return try PathPainting.command(resolved(),document:document,layerID:id,brush:BrushAPI.decode(parameters["brush"],base:brush),stroke:stroke,simulatePressure:pressure)
    }
    var output:VectorPath
    if name=="path.draw" {
      try pathFields(["points"],["method","closed","corners","tolerance","pathID","name","workPath"])
      let raw=try BrushAPI.merge(parameters["points"]!,schema:PathAPI.schema("points")),points=try JSONDecoder().decode([PathPoint].self,from:JSONSerialization.data(withJSONObject:raw)),closed=try pathFlag("closed",false),method=try parameters["method"].map{_ in try string("method")} ?? "freeform"
      if method=="freeform"{guard parameters["corners"]==nil else{throw AutomationFailure(status:400,message:"Corner indices require Curvature Pen.")};output=VectorPath(components:[try PathConstruction.fitted(points,tolerance:tolerance,closed:closed)])}
      else if method=="curvature"{
        guard parameters["tolerance"]==nil else{throw AutomationFailure(status:400,message:"Curve Fit applies to Freeform Pen only.")}
        let corners=try parameters["corners"].map{try BrushAPI.merge($0,schema:PathAPI.schema("corners")) as! [Double]} ?? []
        guard corners.allSatisfy({Int($0)<points.count}),!closed || points.count>=3 else{throw AutomationFailure(status:400,message:"Invalid curvature corner index or closed path.")}
        output=VectorPath(components:[try PathConstruction.curvature(.init(knots:points.enumerated().map{.init($0.element,smooth:!corners.contains(Double($0.offset)))},closed:closed))])
      }else{throw AutomationFailure(status:400,message:"Unknown path drawing method.")}
    }else {
      let operation=try string("operation")
      switch operation {
      case "save":try pathFields(["operation","path"],["pathID","name","workPath"]);output=try ShapeAPI.decode(VectorPath.self,parameters["path"],schema:PathAPI.path,base:VectorPath())
      case "delete":try pathFields(["operation","pathID"],[]);_ = try resolved();return .deletePath(try actionUUID("pathID"))
      case "selection":
        try pathFields(["operation"],["pathID","selectionMode","feather","antiAlias"])
        let mode=try ShapeAPI.decode(SelectionMode.self,parameters["selectionMode"],schema:PathAPI.schema("selectionMode"),base:.replace),feather=try parameters["feather"].map{_ in try number("feather",range:0...100)} ?? 0
        return .selectionCoverage(try VectorRasterizer.coverage(resolved(),width:document.width,height:document.height,antiAlias:pathFlag("antiAlias",true),emptyRevealsAll:selectedIsVectorMask && parameters["pathID"]==nil).feathered(radius:feather),mode)
      case "vectorMask":try pathFields(["operation","layerID"],["pathID"]);return .vectorMask(try actionUUID("layerID"),VectorMask(path:try resolved()))
      case "vectorMaskRevealAll", "vectorMaskHideAll":
        try pathFields(["operation", "layerID"], [])
        let id = try actionUUID("layerID")
        guard let layer = document.layers.first(where: { $0.id == id }) else {
          throw AutomationFailure(status: 404, message: "Layer not found.")
        }
        guard layer.vectorMask == nil else {
          throw AutomationFailure(status: 422, message: "The layer already has a vector mask.")
        }
        return .vectorMask(id, VectorMask(path: VectorPath(inverted: operation == "vectorMaskHideAll")))
      case "vectorMaskProperties":
        try pathFields(["operation", "layerID", "maskProperties"], [])
        let id = try actionUUID("layerID")
        guard let layer = document.layers.first(where: { $0.id == id })
        else { throw AutomationFailure(status: 404, message: "Layer not found.") }
        guard var mask = layer.vectorMask
        else { throw AutomationFailure(status: 422, message: "This layer has no vector mask.") }
        guard let value = parameters["maskProperties"],
          let fields = try BrushAPI.merge(value, schema: PathAPI.vectorMaskPropertiesSchema, path: "maskProperties") as? [String: Any],
          !fields.isEmpty
        else { throw AutomationFailure(status: 400, message: "Supply a vector mask setting.") }
        if let enabled = fields["enabled"] as? Bool { mask.enabled = enabled }
        if let linked = fields["linked"] as? Bool { mask.linked = linked }
        if let density = fields["density"] as? Double { mask.density = Float(density) }
        if let feather = fields["feather"] as? Double { mask.feather = feather }
        return .vectorMask(id, mask)
      default:throw AutomationFailure(status:400,message:"Unknown path operation.")
      }
    }
    try output.validate()
    let explicit=try parameters["pathID"].map{_ in try actionUUID("pathID")},old=explicit.flatMap{id in document.paths?.first{$0.id==id}}
    guard explicit==nil || old != nil else{throw AutomationFailure(status:404,message:"Path not found.")}
    var saved=old ?? NamedPath();saved.path=output
    if parameters["name"] != nil{saved.name=try string("name")}
    saved.isWorkPath=try pathFlag("workPath",old?.isWorkPath ?? true)
    if saved.isWorkPath,explicit==nil,let work=document.paths?.first(where:\.isWorkPath){saved.id=work.id}
    return .savePath(saved)
  }
}
extension VectorMask {
  var apiProperties: [String: Any] {
    ["enabled": enabled, "linked": linked, "density": density, "feather": feather]
  }
}

extension EditorStore {
  var pathState:[String:Any]{
    let target:String,id:UUID?
    switch pathTarget{case .saved(let value):target="saved";id=value;case .vectorMask(let value):target="vectorMask";id=value;case .shape(let value):target="shape";id=value;case nil:target="none";id=nil}
    return ["illustratorExport":IllustratorPathExportAPI.state(self),"fill":pathFillState,"paths":(document.paths ?? []).map{BrushAPI.json($0)},"selectedID":id?.uuidString as Any? ?? NSNull(),"target":target,"selectedPath":selectedVectorPath.map{BrushAPI.json($0)} ?? NSNull(),"tolerance":pathCurveFit,"operation":pathOperation.rawValue,"gestureActive":freeformGesture != nil || pathGesture != nil || pathMarquee != nil,"editable":pathIsEditable,"tool":selectedTool.id,"transformSelection":PathTransformAPI.selection(pathTransformSelection),"canTransform":canBeginPathTransform,"marqueePreview":pathMarquee?.preview.map(PathTransformAPI.selection) as Any? ?? NSNull(),"selectedTargets":PathGroupsAPI.state(selectedPathChoices),"marqueeTargets":PathGroupsAPI.state(pathMarquee?.previewChoices ?? [])]
  }
  func configurePath(_ command:AutomationCommand)throws{
    try command.pathFields([], ["tool","tolerance","combine","pathID","layerID","vectorMaskLayerID","marquee","extend"])
    let targetFields = ["pathID","layerID","vectorMaskLayerID"].filter { command.parameters[$0] != nil }
    guard targetFields.count <= 1 else{throw AutomationFailure(status:400,message:"Choose one path target.")}
    guard command.parameters["marquee"] != nil || command.parameters["extend"] == nil else {
      throw AutomationFailure(status: 400, message: "Supply a path marquee when setting extend.")
    }
    let tolerance=try command.parameters["tolerance"].map{_ in try command.number("tolerance",range:0.5...10)} ?? pathCurveFit
    let operation=try ShapeAPI.decode(PathOperation.self,command.parameters["combine"],schema:PathAPI.schema("combine"),base:pathOperation)
    var selected:WorkspaceTool?
    if command.parameters["tool"] != nil{let name=try command.string("tool");guard ["pen","freeformPen","curvaturePen","pathSelection","directSelection"].contains(name) else{throw AutomationFailure(status:400,message:"Unknown path tool.")};selected=WorkspaceCatalog.tool(name)}
    let explicitTarget: PathTarget?
    switch targetFields.first {
    case "pathID": explicitTarget = .saved(try command.actionUUID("pathID"))
    case "layerID": explicitTarget = .shape(try command.actionUUID("layerID"))
    case "vectorMaskLayerID": explicitTarget = .vectorMask(try command.actionUUID("vectorMaskLayerID"))
    default: explicitTarget = nil
    }
    if let explicitTarget, (try? PathTransform.path(explicitTarget, in: document)) == nil {
      throw AutomationFailure(status: 404, message: "Path not found.")
    }
    var selection: PathTransformSelection?
    if let value = command.parameters["marquee"] {
      let marquee = try command.pathMarquee(value)
      guard let target = explicitTarget ?? pathTarget,
            let path = try? PathTransform.editablePath(target, in: document) else {
        throw AutomationFailure(status: 422, message: "Select an editable path for the marquee.")
      }
      let extend = try command.pathFlag("extend", false)
      let prior = extend && target == pathTarget ? pathTransformSelection : nil
      selection = marquee.selection(in: path, extending: prior)
    }
    pathCurveFit = tolerance
    pathOperation = operation
    if let explicitTarget, selection == nil || pathTarget != explicitTarget { selectPath(explicitTarget) }
    if let native = selected?.native { tool = native }
    if let selection { applyMarqueeSelection(selection) }
    if rendering { render() } else { revision += 1 }
  }
}

extension AutomationCommand {
  func pathMarquee(_ value: AutomationValue) throws -> PathMarqueeSelection {
    let validated = try BrushAPI.merge(value, schema: PathAPI.schema("marquee"), path: "marquee")
    guard let points = validated as? [String: [String: Double]],
          let x1 = points["start"]?["x"], let y1 = points["start"]?["y"],
          let x2 = points["end"]?["x"], let y2 = points["end"]?["y"]
    else { throw AutomationFailure(status: 400, message: "Supply two finite document points.") }
    return .init(start: .init(x1,y1), end: .init(x2,y2))
  }
}
