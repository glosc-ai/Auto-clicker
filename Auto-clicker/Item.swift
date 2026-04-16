//
//  Item.swift
//  Auto-clicker
//
//  Created by XiaoM on 2026/4/16.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}
